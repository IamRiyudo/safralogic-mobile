/// Tradução da decisão de `GenerateSoilDiagnosisService.java` (backend), mais
/// `SampleField.java`, `SoilReportOrigin.describeLayer` e `SoilDiagnosis.java`.
///
/// Diagnóstico do talhão a partir do laudo lido: índices e balanço de cada camada
/// conferida, calagem na camada de 0-20 cm e gesso com a de 20-40 cm. Nada é
/// inventado: a calagem é a NC do manual a PRNT 100% (o PRNT do calcário comprado
/// nunca é presumido), o alvo e o ciclo vêm da cultura do talhão
/// (`CropDefaultsResolver`) e o que falta vira pendência em texto. Não chama
/// modelo de IA: é regra determinística (conferido: o módulo `agrocalculator` do
/// backend não usa `ChatClient` nem `ChatModel`).
///
/// O serviço Java também grava cada cálculo no banco e troca os automáticos
/// anteriores; isso é persistência e fica com a camada de dados do app. Aqui sai
/// o PLANO: que cálculo rodar, com que pedido, em que camada, e as pendências.
/// Cada [PlannedCalculation] vira, na gravação, um `POST .../agro-calculations/...`
/// (o servidor recalcula a partir do pedido).
library;

import '../core/java_decimal.dart';
import '../enums/agronomic_method.dart';
import '../enums/soil_region.dart';
import '../enums/units.dart';
import '../model/domain_requests.dart';
import '../model/inputs.dart';
import '../model/soil_sample.dart';
import 'crop_defaults_resolver.dart';
import 'soil_fertility_indices_calculator.dart';

/// `ConsistencyStatus` do laudo (módulo `soilanalysis`), só o que o diagnóstico lê.
enum LayerConsistency {
  ok('OK'),
  divergent('DIVERGENT'),
  notPossible('NOT_POSSIBLE'),
  outOfRange('OUT_OF_RANGE');

  const LayerConsistency(this.code);

  final String code;

  static LayerConsistency fromCode(String code) => values.firstWhere((s) => s.code == code);
}

/// Uma camada (ou amostra) do laudo lido, com o que o diagnóstico usa.
class DiagnosisLayer {
  const DiagnosisLayer({
    required this.id,
    this.rowIndex,
    this.depthFromCm,
    this.depthToCm,
    this.sampleLabel,
    this.calcium,
    this.magnesium,
    this.potassium,
    this.sodium,
    this.aluminum,
    this.potentialAcidity,
    this.clayPercent,
    this.smpIndex,
    this.consistencyStatus,
    this.fieldId,
  });

  final int id;
  final int? rowIndex;
  final int? depthFromCm;
  final int? depthToCm;
  final String? sampleLabel;
  final JavaDecimal? calcium;
  final JavaDecimal? magnesium;
  final JavaDecimal? potassium;
  final JavaDecimal? sodium;
  final JavaDecimal? aluminum;
  final JavaDecimal? potentialAcidity;
  final JavaDecimal? clayPercent;
  final JavaDecimal? smpIndex;
  final LayerConsistency? consistencyStatus;

  /// Talhão ligado na revisão do laudo (EXT-09); nulo quando ainda não foi ligado.
  final int? fieldId;
}

/// O talhão com a área, a cultura cadastrada e a UF da fazenda.
class DiagnosisField {
  const DiagnosisField({this.area, this.crop, this.uf});

  final JavaDecimal? area;
  final String? crop;
  final String? uf;
}

/// O que o diagnóstico precisa: o talhão do laudo, as camadas e os talhões.
class DiagnosisInput {
  const DiagnosisInput({required this.reportFieldId, required this.layers, required this.fields});

  final int reportFieldId;
  final List<DiagnosisLayer> layers;
  final Map<int, DiagnosisField> fields;
}

/// Um cálculo a gravar. [request] é o pedido de domínio (`SoilSample`,
/// `LimingRequirementDomainRequest`, `SmpLimingDomainRequest`,
/// `GypsumRequirementDomainRequest` ou `Boletim100GypsumDomainRequest`).
class PlannedCalculation {
  const PlannedCalculation(this.method, this.fieldId, this.layerId, this.layer, this.request);

  final AgronomicMethod method;
  final int fieldId;
  final int layerId;

  /// Como a camada aparece para o agrônomo ("camada de 0 a 20 cm").
  final String layer;
  final Object request;
}

/// `SoilDiagnosis`: o que gerar e o que ficou pendente.
class DiagnosisPlan {
  const DiagnosisPlan(this.calculations, this.pending);

  final List<PlannedCalculation> calculations;
  final List<String> pending;
}

/// `SoilReportOrigin.describeLayer`.
String describeLayer(int? depthFromCm, int? depthToCm, String? sampleLabel, int? rowIndex) {
  final hasSample = sampleLabel != null && sampleLabel.trim().isNotEmpty;
  if (depthFromCm != null && depthToCm != null) {
    final layer = 'camada de $depthFromCm a $depthToCm cm';
    return hasSample ? 'amostra $sampleLabel, $layer' : layer;
  }
  if (hasSample) return 'amostra $sampleLabel';
  return 'linha ${rowIndex == null ? '?' : rowIndex + 1} do laudo';
}

/// A NC do manual é para PRNT 100%; o PRNT do calcário comprado nunca é presumido.
final JavaDecimal _manualPrnt = JavaDecimal.parse('100');

class _FieldContext {
  const _FieldContext(this.fieldId, this.area, this.region, this.defaults);

  final int fieldId;
  final JavaDecimal? area;
  final SoilRegion region;
  final CropDefaults defaults;
}

class SoilDiagnosisPlanner {
  const SoilDiagnosisPlanner([
    this._cropDefaults = const CropDefaultsResolver(),
    this._indices = const SoilFertilityIndicesCalculator(),
  ]);

  final CropDefaultsResolver _cropDefaults;
  final SoilFertilityIndicesCalculator _indices;

  DiagnosisPlan plan(DiagnosisInput input) {
    // Laudo de várias amostras sem profundidade: cada amostra pode ser de um talhão (EXT-09).
    final multiSample = _isMultiSample(input.layers);
    final calculations = <PlannedCalculation>[];
    final pending = <String>[];
    final usable = <DiagnosisLayer>[];
    for (final layer in input.layers) {
      final name = _name(layer);
      if (_sampleField(input, layer, multiSample) == null) {
        pending.add(
          'A $name não está ligada a um talhão: o laudo tem várias amostras e cada uma '
          'pode ser de um talhão. Ligue na revisão do laudo.',
        );
      } else if (!_isUsable(layer)) {
        pending.add(
          'A $name tem teores que não batem com o laudo ou fora do plausível: revise '
          'a camada antes de calcular.',
        );
      } else if (_sample(layer) == null) {
        pending.add('A $name não tem Ca, Mg, K e H+Al lidos: complete na revisão do laudo.');
      } else {
        usable.add(layer);
      }
    }
    final contexts = <int, _FieldContext>{};
    for (final layer in usable) {
      final fieldId = _sampleField(input, layer, multiSample)!;
      final context = contexts.putIfAbsent(fieldId, () => _fieldContext(input, fieldId));
      final sample = _sample(layer)!;
      calculations.add(
        PlannedCalculation(AgronomicMethod.soilFertilityIndices, context.fieldId, layer.id, _name(layer), sample),
      );
      calculations.add(
        PlannedCalculation(AgronomicMethod.cationBalance, context.fieldId, layer.id, _name(layer), sample),
      );
      if (_isDepth(layer, 0, 20)) _liming(context, layer, sample, calculations, pending);
      if (_isDepth(layer, 20, 40)) _gypsum(context, layer, sample, calculations, pending);
    }
    return DiagnosisPlan(calculations, pending);
  }

  _FieldContext _fieldContext(DiagnosisInput input, int fieldId) {
    final field = input.fields[fieldId] ?? (throw StateError('Talhão $fieldId fora do pedido'));
    final region = SoilRegion.ofUf(field.uf);
    return _FieldContext(fieldId, field.area, region, _cropDefaults.resolve(region, field.crop));
  }

  /// OK ou NOT_POSSIBLE (sem índice impresso para conferir; a origem grava "não conferida").
  static bool _isUsable(DiagnosisLayer layer) =>
      layer.consistencyStatus == LayerConsistency.ok || layer.consistencyStatus == LayerConsistency.notPossible;

  void _liming(
    _FieldContext context,
    DiagnosisLayer layer,
    SoilSample sample,
    List<PlannedCalculation> out,
    List<String> pending,
  ) {
    final target = context.defaults.liming;
    final application = LimeApplication.standard();
    if (context.region.limingMethod == AgronomicMethod.limingSmpIndex) {
      if (target == null || target.targetPh == null) {
        pending.add('Calagem: ${_reason(context)}');
      } else if (layer.smpIndex == null) {
        pending.add(
          'Calagem: a ${_name(layer)} não tem índice SMP lido, e no RS e em SC a dose sai '
          'da tabela do SMP.',
        );
      } else {
        out.add(
          PlannedCalculation(
            AgronomicMethod.limingSmpIndex,
            context.fieldId,
            layer.id,
            _name(layer),
            SmpLimingDomainRequest(
              layer.smpIndex!,
              target.targetPh!,
              _manualPrnt,
              context.area,
              application,
              null,
              null,
              null,
              null,
            ),
          ),
        );
      }
      return;
    }
    if (context.region == SoilRegion.undefined || target == null || target.targetBaseSaturation == null) {
      pending.add('Calagem: ${_reason(context)}');
      return;
    }
    out.add(
      PlannedCalculation(
        AgronomicMethod.limingBaseSaturation,
        context.fieldId,
        layer.id,
        _name(layer),
        LimingRequirementDomainRequest(
          sample,
          JavaDecimal.fromInt(target.targetBaseSaturation!),
          _manualPrnt,
          context.area,
          application,
          null,
        ),
      ),
    );
  }

  void _gypsum(
    _FieldContext context,
    DiagnosisLayer layer,
    SoilSample sample,
    List<PlannedCalculation> out,
    List<String> pending,
  ) {
    final method = context.region.gypsumMethod;
    if (method == null) {
      pending.add('Gesso: a região da fazenda não tem método de gesso calibrado na calculadora.');
      return;
    }
    if (layer.clayPercent == null) {
      pending.add('Gesso: a ${_name(layer)} não tem argila lida.');
      return;
    }
    final crop = context.defaults.gypsum;
    if (crop == null) {
      pending.add('Gesso: ${_reason(context)}');
      return;
    }
    // m% da própria camada de 20-40 cm, pela mesma regra dos índices.
    final aluminumSaturation = _indices.calculate(sample).aluminumSaturation;
    if (method == AgronomicMethod.gypsumBoletim100) {
      out.add(
        PlannedCalculation(
          method,
          context.fieldId,
          layer.id,
          _name(layer),
          Boletim100GypsumDomainRequest(
            layer.clayPercent!,
            ClayUnit.percent,
            crop.boletim100Crop,
            aluminumSaturation,
            layer.calcium,
            CationUnit.cmolcDm3,
            context.area,
            null,
          ),
        ),
      );
      return;
    }
    if (crop.cropCycleType == null) {
      pending.add('Gesso: ${crop.cycleReason}');
      return;
    }
    out.add(
      PlannedCalculation(
        method,
        context.fieldId,
        layer.id,
        _name(layer),
        GypsumRequirementDomainRequest(
          layer.clayPercent!,
          ClayUnit.percent,
          crop.cropCycleType!,
          aluminumSaturation,
          layer.calcium,
          CationUnit.cmolcDm3,
          context.area,
          null,
        ),
      ),
    );
  }

  /// Por que a cultura não deu alvo: o motivo da CALC-09, ou a falta de cultura.
  static String _reason(_FieldContext context) =>
      context.defaults.limingReason ?? 'a cultura do talhão não dá alvo para esta região.';

  /// Ca, Mg, K e H+Al lidos: o mínimo da soma de bases e da CTC. O laudo já vem em cmolc/dm3.
  static SoilSample? _sample(DiagnosisLayer layer) {
    if (layer.calcium == null || layer.magnesium == null || layer.potassium == null || layer.potentialAcidity == null) {
      return null;
    }
    return SoilSample(
      layer.calcium,
      layer.magnesium,
      layer.potassium,
      layer.sodium,
      layer.aluminum,
      layer.potentialAcidity,
      CationUnit.cmolcDm3,
    );
  }

  static bool _isDepth(DiagnosisLayer layer, int from, int to) => layer.depthFromCm == from && layer.depthToCm == to;

  static String _name(DiagnosisLayer layer) =>
      describeLayer(layer.depthFromCm, layer.depthToCm, layer.sampleLabel, layer.rowIndex);

  /// `SampleField.isMultiSample`: várias linhas sem profundidade são amostras, não camadas de um ponto.
  static bool _isMultiSample(List<DiagnosisLayer> layers) =>
      layers.length > 1 && layers.any((layer) => layer.depthFromCm == null);

  /// `SampleField.of`: o talhão da amostra, ou nulo quando ela ainda não foi ligada a um.
  static int? _sampleField(DiagnosisInput input, DiagnosisLayer layer, bool multiSample) {
    if (layer.fieldId != null) return layer.fieldId;
    return multiSample ? null : input.reportFieldId;
  }
}
