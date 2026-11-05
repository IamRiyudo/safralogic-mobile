import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/data/paged_list.dart' show PageResult;
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/surface.dart';
import '../common/error_text.dart';
import '../soil/review/calculator_layer_picker.dart';
import '../soil/review/review_models.dart' show SoilLayer;
import '../soil/review/review_repository.dart';
import '../soil/soil_models.dart' show SoilAnalysis;
import '../soil/soil_repository.dart';
import 'calculator_history_page.dart';
import 'calculator_inputs.dart';
import 'calculator_method.dart';
import 'calculator_reading.dart';
import 'calculator_repository.dart';

/// Tempo sem digitar antes de recalcular no backend: responde rápido sem chamar
/// a cada tecla (300 ms no web; um pouco mais no celular, onde a rede é pior).
const calculatorDebounce = Duration(milliseconds: 400);

/// Calculadora agronômica do talhão: seis métodos (índices, balanço, calagem
/// por V%, SMP e Al/Ca+Mg, e gesso pela CT 32 ou pelo Boletim 100), resultado
/// ao vivo e gravação no histórico.
///
/// Toda a conta é do backend (`/agro-calculations/*`), como no web; aqui só se
/// monta e valida a entrada e se mostra a resposta.
class CalculatorPage extends StatefulWidget {
  const CalculatorPage({super.key, required this.fieldId});

  final int fieldId;

  @override
  State<CalculatorPage> createState() => _CalculatorPageState();
}

class _Option {
  const _Option(this.code, this.label, {this.detail, this.badge});

  final String code;
  final String label;
  final String? detail;
  final String? badge;
}

const _units = [_Option('CMOLC_DM3', 'cmolc/dm³'), _Option('MMOLC_DM3', 'mmolc/dm³')];
const _clayUnits = [_Option('PERCENT', '%'), _Option('G_KG', 'g/kg')];
const _phTargets = [_Option('PH_5_5', 'pH 5,5'), _Option('PH_6_0', 'pH 6,0'), _Option('PH_6_5', 'pH 6,5')];
const _cycles = [
  _Option('ANNUAL', 'Anual', detail: '50 × argila (%), corrige 20–60 cm'),
  _Option('PERENNIAL', 'Perene', detail: '75 × argila (%), corrige 20–80 cm'),
];
const _manuals = [
  _Option('GYPSUM_CLAY_CONTENT', 'Circular Técnica 32', detail: 'Embrapa Cerrados: 50 ou 75 × argila (%)'),
  _Option('GYPSUM_BOLETIM_100', 'Boletim 100', detail: 'IAC, São Paulo: 6 × argila (g/kg)'),
];

class _CalculatorPageState extends State<CalculatorPage> {
  CalculatorRepository? _repository;
  List<SoilAnalysis> _readAnalyses = const [];
  SoilReviewRepository? _soilReview;

  /// Camada do laudo de onde vieram os teores; nula quando foram digitados.
  int? _soilLayerId;
  bool _started = false;
  bool _loading = true;
  bool _fieldMissing = false;

  String? _fieldName;
  String? _farmName;
  String? _uf;
  RegionInfo? _region;
  CropSuggestion? _suggestion;
  List<CropOption>? _limingCrops;
  List<CropOption>? _gypsumCrops;

  CalcMethod _method = CalcMethod.indices;
  Map<String, String> _values = {};
  final Map<String, TextEditingController> _controllers = {};
  final Set<String> _touched = {};

  CalcAssembly _assembly = const CalcAssembly();
  CalcReading? _reading;
  String? _readingKey;
  String? _calcError;
  bool _calculating = false;
  int _requestId = 0;
  Timer? _timer;

  bool _saving = false;
  String? _savedKey;
  String? _saveError;

  /// O resultado cru que a tela mostra, para trocar pelo oficial se o servidor
  /// recalcular o cálculo salvo com outro valor.
  Map<String, dynamic>? _readingRaw;

  /// Cálculos salvos que ainda não subiram, com o que a tela mostrou de cada um.
  final Map<int, ({String value, String unit})> _awaitingServer = {};
  StreamSubscription<void>? _changes;

  bool get _boletim100 => _method == CalcMethod.gypsum && _values['gypsumMethod'] == 'GYPSUM_BOLETIM_100';

  String? get _currentKey =>
      _assembly.body == null ? null : '${_method.name}|$_boletim100|${jsonEncode(_assembly.body)}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _repository = CalculatorRepository.of(context);
    _soilReview = SoilReviewRepository.of(context);
    _changes = _repository!.changes.listen((_) => _checkRecalculated());
    _bootstrap();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _changes?.cancel();
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final agenda = AppScope.of(context).agenda;
    final field = agenda.field(widget.fieldId);
    if (field == null) {
      setState(() {
        _loading = false;
        _fieldMissing = true;
      });
      return;
    }
    final farm = agenda.farm(field.farmId);
    _fieldName = field.identification;
    _farmName = farm?.name;
    final uf = farm?.state?.trim();
    _uf = (uf == null || uf.isEmpty) ? null : uf;

    // Cada consulta é tolerada: sem região ou sem cultura a calculadora abre
    // vazia, como no web, e o backend avisa quando o método não é o da região.
    final results = await Future.wait<Object?>([
      _tolerate(() => _uf == null ? Future<RegionInfo?>.value(null) : _repository!.region(_uf!)),
      _tolerate(() => _repository!.cropDefaults(_uf, field.currentCrop)),
      // Laudos já lidos: se a consulta falhar, o seletor some e digitar continua possível.
      _tolerate(() => SoilRepository.of(context).page(widget.fieldId, 0, size: 100)),
    ]);
    if (!mounted) return;
    _region = results[0] as RegionInfo?;
    _suggestion = results[1] as CropSuggestion?;
    _readAnalyses = [
      for (final a in (results[2] as PageResult<SoilAnalysis>?)?.items ?? const <SoilAnalysis>[])
        if (a.state?.canDiagnose ?? false) a,
    ];
    _values = initialValues(
      area: field.area,
      gypsumMethodOfRegion: _region?.gypsumMethod,
      crop: _suggestion,
    );
    final suggested = _region?.suggested ?? const <CalcMethod>[];
    _method = suggested.isEmpty ? CalcMethod.indices : suggested.first;
    setState(() => _loading = false);
    _ensureCrops();
    _changed();
  }

  Future<T?> _tolerate<T>(Future<T?> Function() call) async {
    try {
      return await call();
    } on Exception {
      return null;
    }
  }

  /// Listas de culturas só quando o método as usa; falha deixa o campo livre.
  Future<void> _ensureCrops() async {
    if (_method == CalcMethod.limingMg && _limingCrops == null) {
      final list = await _tolerate(() => _repository!.limingCrops());
      if (mounted) setState(() => _limingCrops = list ?? const []);
    }
    if (_boletim100 && _gypsumCrops == null) {
      final list = await _tolerate(() => _repository!.gypsumCrops());
      if (mounted) setState(() => _gypsumCrops = list ?? const []);
    }
  }

  TextEditingController _controller(String key) =>
      _controllers.putIfAbsent(key, () => TextEditingController(text: _values[key] ?? ''));

  void _setText(String key, String text) {
    _values[key] = text;
    final c = _controllers[key];
    if (c != null && c.text != text) c.text = text;
  }

  void _onTyped(String key, String text) {
    _values[key] = text;
    _changed();
  }

  void _choose(String key, String code) {
    _setText(key, code);
    _changed();
  }

  /// Preenche os teores com os da camada do laudo e guarda de onde vieram.
  void _applyLayer(SoilLayer layer) {
    calculatorValuesFromLayer(layer).forEach(_setText);
    _soilLayerId = layer.id;
    _changed();
  }

  void _selectMethod(CalcMethod method) {
    if (method == _method) return;
    _method = method;
    _reading = null;
    _readingKey = null;
    _calcError = null;
    _ensureCrops();
    _changed();
  }

  void _selectLimingCrop(String code) {
    final crop = _limingCrops?.where((c) => c.code == code).firstOrNull;
    if (crop == null) {
      _setText('limingCrop', '');
    } else {
      _setText('limingCrop', code);
      _setText('maxAluminumSaturation', asTyped(crop.maxAluminumSaturation));
      _setText('requiredCalciumMagnesium', asTyped(crop.requiredCalciumMagnesium));
    }
    _changed();
  }

  /// Remonta a entrada e agenda o cálculo ao vivo.
  void _changed() {
    final assembly = assemble(_method, _values, uf: _uf);
    _timer?.cancel();
    _requestId++;
    setState(() {
      _assembly = assembly;
      _saveError = null;
      _calculating = false;
      if (!assembly.ready) {
        _reading = null;
        _readingKey = null;
        _calcError = null;
      }
    });
    final key = _currentKey;
    if (key == null || key == _readingKey) return;
    setState(() => _calculating = true);
    _timer = Timer(calculatorDebounce, () => _run(key, Map<String, dynamic>.of(assembly.body!)));
  }

  Future<void> _run(String key, Map<String, dynamic> body) async {
    final id = ++_requestId;
    try {
      final result = await _repository!.calculate(_method, body, boletim100: _boletim100);
      if (!mounted || id != _requestId) return;
      setState(() {
        _reading = readResult(_method, result);
        _readingRaw = result;
        _readingKey = key;
        _calcError = null;
        _calculating = false;
      });
    } on Exception catch (e) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _calcError = errorText(e, 'Não foi possível calcular.');
        _calculating = false;
      });
    }
  }

  bool get _canSave {
    final key = _currentKey;
    return key != null &&
        key == _readingKey &&
        !_calculating &&
        !_saving &&
        _calcError == null &&
        key != _savedKey;
  }

  Future<void> _save() async {
    final key = _currentKey;
    final body = _assembly.body;
    if (key == null || body == null || !_canSave) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    final toast = AppToast.of(context);
    try {
      final saved = await _repository!.save(widget.fieldId, _method, body,
          boletim100: _boletim100, soilAnalysisLayerId: _soilLayerId);
      if (!mounted) return;
      _awaitingServer[saved.id] = savedSummary(saved.method, saved.result);
      toast.show('Cálculo salvo no histórico', description: 'Sobe com sinal e o servidor confere o resultado.');
      setState(() {
        _saving = false;
        _savedKey = key;
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = errorText(e, 'Não foi possível salvar o cálculo no histórico.');
      });
    }
  }

  /// O servidor recalcula o cálculo salvo quando ele sobe, e o valor dele é o
  /// oficial: se diferir do que a tela mostrou, troca e avisa.
  Future<void> _checkRecalculated() async {
    for (final entry in _awaitingServer.entries.toList()) {
      final recalculated = await _repository!.recalculation(
        entry.key,
        shownValue: entry.value.value,
        shownUnit: entry.value.unit,
      );
      if (!mounted) return;
      if (recalculated == null) {
        // Subiu e confere: nada a avisar. Sem linha confirmada ainda, segue esperando.
        if (await _repository!.isConfirmed(entry.key)) _awaitingServer.remove(entry.key);
        continue;
      }
      _awaitingServer.remove(entry.key);
      final raw = _readingRaw;
      if (_savedKey != null && _savedKey == _currentKey && raw != null) {
        setState(() => _reading = readResult(_method, {...recalculated.official.result, 'method': raw['method']}));
      }
      AppToast.of(context).show(recalculated.message, kind: ToastKind.warning);
    }
  }

  void _openHistory() => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => CalculatorHistoryPage(fieldId: widget.fieldId)),
      );

  // ---- campos ----

  Widget _num(String key, String label, {String? unit, String? hint, bool optional = false}) {
    final error = _touched.contains(key) ? _assembly.errors[key] : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) {
          if (!focused && !_touched.contains(key)) setState(() => _touched.add(key));
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FieldLabel(unit == null ? label : '$label ($unit)', optional: optional),
            AppTextField(
              key: Key('field-$key'),
              controller: _controller(key),
              hint: hint == null ? null : 'ex.: $hint',
              keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-]'))],
              onChanged: (text) => _onTyped(key, text),
            ),
            if (error != null) _InlineError(error),
          ],
        ),
      ),
    );
  }

  Widget _choice(
    String key,
    String label,
    List<_Option> options, {
    String placeholder = 'Escolha',
    bool optional = false,
    String? current,
    ValueChanged<String>? onPicked,
  }) {
    final value = current ?? _values[key] ?? '';
    final selected = options.where((o) => o.code == value).firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FieldLabel(label, optional: optional),
          FieldBox(
            key: Key('choice-$key'),
            text: selected?.label ?? placeholder,
            placeholder: selected == null,
            icon: LucideIcons.chevronsUpDown,
            onTap: () async {
              final picked = await _pick(context, title: label, options: options, current: value);
              if (picked != null) (onPicked ?? (c) => _choose(key, c))(picked);
            },
          ),
          if (selected?.detail != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                selected!.detail!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textoSecundario),
              ),
            ),
        ],
      ),
    );
  }

  Widget _group(String title, List<Widget> children, {Widget? trailing}) => Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SurfaceTitle(title, trailing: trailing),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ],
        ),
      );

  List<Widget> _sampleGroup({bool aluminumRequired = false}) => [
        _group('Teores do laudo', [
          _choice('unit', 'Unidade dos teores', _units),
          _num('calcium', 'Cálcio (Ca²⁺)', unit: _unitLabel('unit'), hint: '3,5'),
          _num('magnesium', 'Magnésio (Mg²⁺)', unit: _unitLabel('unit'), hint: '1,2'),
          _num('potassium', 'Potássio (K⁺)', unit: _unitLabel('unit'), hint: '0,3'),
          _num('sodium', 'Sódio (Na⁺)', unit: _unitLabel('unit'), optional: true),
          _num('aluminum', 'Alumínio (Al³⁺)', unit: _unitLabel('unit'), optional: !aluminumRequired),
          _num('potentialAcidity', 'Acidez potencial (H+Al)', unit: _unitLabel('unit'), hint: '4,2'),
        ]),
      ];

  String _unitLabel(String key) => _units.firstWhere((u) => u.code == _values[key], orElse: () => _units.first).label;

  List<Widget> _limestoneGroups() => [
        _group('Calcário e aplicação', [
          _num('limestonePrnt', 'PRNT do calcário', unit: '%', hint: '85'),
          _num('areaHectares', 'Área a corrigir', unit: 'ha', optional: true),
          _num('incorporationDepthCm', 'Profundidade de incorporação', unit: 'cm'),
          _num('coveredSurfacePercent', 'Superfície coberta', unit: '%'),
        ]),
        _group('Custo da correção', [
          _num('limestonePrice', 'Preço do calcário', unit: 'R\$/t', optional: true),
          _num('limestoneFreight', 'Frete até a propriedade', unit: 'R\$/t', optional: true),
        ]),
      ];

  List<Widget> _methodGroups() {
    switch (_method) {
      case CalcMethod.indices:
      case CalcMethod.balance:
        return _sampleGroup();
      case CalcMethod.limingBase:
        return [
          ..._sampleGroup(),
          _group('Saturação desejada', [_num('targetBaseSaturation', 'Saturação por bases desejada (V2)', unit: '%')]),
          ..._limestoneGroups(),
        ];
      case CalcMethod.limingSmp:
        return [
          _group('Laudo e cultura', [
            _num('smpIndex', 'Índice SMP', hint: '5,7'),
            _choice('targetPh', 'pH em água desejado', _phTargets, placeholder: 'Escolha pela cultura (Tabela 5.1)'),
          ]),
          _group('Solo pouco tamponado', [
            _choice('unit', 'Unidade do alumínio', _units),
            _num('organicMatter', 'Matéria orgânica (MO)', unit: '%', optional: true),
            _num('aluminum', 'Alumínio (Al³⁺)', unit: _unitLabel('unit'), optional: true),
          ]),
          ..._limestoneGroups(),
        ];
      case CalcMethod.limingMg:
        return [
          ..._sampleGroup(aluminumRequired: true),
          _group('Capacidade-tampão (Y), camada de 0–20 cm', [
            _num('remainingPhosphorus', 'P-remanescente', unit: 'mg/L', hint: '9,4'),
            _num('limingClayContent', 'Argila (0–20 cm)',
                unit: _values['limingClayUnit'] == 'G_KG' ? 'g/kg' : '%', optional: true),
            _choice('limingClayUnit', 'Unidade da argila', _clayUnits),
          ]),
          _group('Cultura (Quadro 8.1)', [
            _choice(
              'limingCrop',
              'Cultura',
              [for (final c in _limingCrops ?? const <CropOption>[]) _Option(c.code, c.label, detail: c.group)],
              placeholder: _limingCrops == null ? 'Carregando...' : 'Escolha para preencher mt e X',
              optional: true,
              onPicked: _selectLimingCrop,
            ),
            _num('maxAluminumSaturation', 'Saturação por Al tolerada (mt)', unit: '%'),
            _num('requiredCalciumMagnesium', 'Ca+Mg exigido (X)', unit: 'cmolc/dm³'),
          ]),
          ..._limestoneGroups(),
        ];
      case CalcMethod.gypsum:
        final regionManual = _region?.gypsumMethod;
        return [
          _group('Manual do gesso', [
            _choice(
              'gypsumMethod',
              'Manual',
              [
                for (final m in _manuals)
                  _Option(m.code, m.label, detail: m.detail, badge: regionManual == m.code ? 'Método da região' : null),
              ],
              onPicked: (code) {
                _choose('gypsumMethod', code);
                _ensureCrops();
              },
            ),
          ]),
          _group('Argila e cultura', [
            _num('clayContent', 'Teor de argila', unit: _values['clayUnit'] == 'G_KG' ? 'g/kg' : '%'),
            _choice('clayUnit', 'Unidade da argila', _clayUnits),
            if (_boletim100)
              _choice(
                'gypsumCrop',
                'Cultura',
                [for (final c in _gypsumCrops ?? const <CropOption>[]) _Option(c.code, c.label)],
                placeholder: _gypsumCrops == null ? 'Carregando...' : 'Critério geral',
                current: (_values['gypsumCrop'] ?? '').isEmpty ? _gypsumCrops?.firstOrNull?.code : null,
              )
            else
              _choice('cropCycleType', 'Ciclo da cultura', _cycles, placeholder: 'Escolha pela cultura'),
            _num('areaHectares', 'Área a corrigir', unit: 'ha', optional: true),
          ]),
          _group('Camada de 20–40 cm, que decide a indicação', [
            _num('subsurfaceAluminumSaturation', 'Saturação por alumínio (m)', unit: '%', optional: true),
            _num('subsurfaceCalcium', 'Cálcio (Ca²⁺)', unit: _unitLabel('calciumUnit'), optional: true),
            _choice('calciumUnit', 'Unidade do cálcio', _units),
          ]),
          _group('Custo da correção', [
            _num('gypsumPrice', 'Preço do gesso', unit: 'R\$/t', optional: true),
            _num('gypsumFreight', 'Frete até a propriedade', unit: 'R\$/t', optional: true),
          ]),
        ];
    }
  }

  // ---- resultado ----

  Widget _resultSurface(BuildContext context) {
    final reading = _reading;
    final stale = reading != null && (_calculating || _readingKey != _currentKey);
    final children = <Widget>[];

    if (_assembly.pending.isNotEmpty) {
      children.add(AppAlert(
        kind: AlertKind.info,
        message: 'Falta informar: ${_assembly.pendingLabels.join(', ')}',
      ));
    }
    if (_assembly.errors.isNotEmpty) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 12));
      children.add(AppAlert(
        kind: AlertKind.warning,
        message: 'Corrija: ${_assembly.errorLabels.join(', ')}',
      ));
    }
    if (_calcError != null) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 12));
      children.add(AppAlert(message: _calcError!));
    }
    if (_assembly.ready && reading == null && _calcError == null) {
      children.add(const Skeleton(height: 72, radius: 10));
    }
    if (reading != null && _assembly.ready) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 12));
      children.add(Opacity(opacity: stale ? 0.5 : 1, child: _ReadingView(reading: reading)));
      if (stale) {
        children.add(const SizedBox(height: 8));
        children.add(Text('Atualizando o resultado...', style: Theme.of(context).textTheme.bodySmall));
      }
    }
    if (_savedKey != null && _savedKey == _currentKey) {
      children.add(const SizedBox(height: 12));
      children.add(AppAlert(
        kind: AlertKind.success,
        message: 'Este cálculo está no histórico do talhão. Mude um valor para salvar outro.',
        actionLabel: 'Ver no histórico',
        onAction: _openHistory,
      ));
    }
    if (_saveError != null) {
      children.add(const SizedBox(height: 12));
      children.add(AppAlert(message: _saveError!));
    }

    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SurfaceTitle(_method.label),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ],
      ),
    );
  }

  Widget _bottomBar(BuildContext context) {
    final reading = _reading;
    final showing = reading != null && _assembly.ready && _readingKey == _currentKey && !_calculating;
    final texts = Theme.of(context).textTheme;
    final saved = _savedKey != null && _savedKey == _currentKey;
    return Material(
      color: AppColors.cartao,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: showing
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(reading.main.label,
                              style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                          Text(
                            _valueWithUnit(reading.main),
                            style: texts.titleLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      )
                    : Text(
                        _calculating ? 'Calculando...' : 'O resultado aparece aqui',
                        style: texts.bodyMedium?.copyWith(color: AppColors.textoSecundario),
                      ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: _canSave ? _save : null,
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                icon: Icon(saved ? LucideIcons.check : LucideIcons.save, size: 18),
                label: Text(_saving ? 'Salvando...' : (saved ? 'Salvo' : 'Salvar')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Calculadora'),
        actions: [
          IconButton(
            tooltip: 'Histórico de cálculos',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            icon: const Icon(LucideIcons.history),
            onPressed: _openHistory,
          ),
        ],
      ),
      bottomNavigationBar: _loading || _fieldMissing ? null : _bottomBar(context),
      body: _body(context),
    );
  }

  Widget _body(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [Skeleton(height: 120, radius: 16), SizedBox(height: 16), Skeleton(height: 280, radius: 16)],
        ),
      );
    }
    if (_fieldMissing) {
      return const EmptyState(
        icon: LucideIcons.searchX,
        title: 'Talhão não encontrado',
        message: 'Ele pode ter sido excluído. Volte e atualize a lista de talhões.',
      );
    }
    final suggested = _region?.suggested ?? const <CalcMethod>[];
    final hasSuggestion = _suggestion?.limingSource != null;
    final groups = <Widget>[
      Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SurfaceTitle('Método'),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DetailLine(label: 'Talhão', value: _fieldName),
                  DetailLine(label: 'Fazenda', value: _uf == null ? _farmName : '$_farmName, $_uf'),
                  const SizedBox(height: 8),
                  FieldBox(
                    key: const Key('choice-method'),
                    text: '${_method.label}, ${_method.description}',
                    icon: LucideIcons.chevronsUpDown,
                    onTap: () async {
                      final picked = await _pick(
                        context,
                        title: 'Método',
                        current: _method.name,
                        options: [
                          for (final m in CalcMethod.values)
                            _Option(m.name, m.label,
                                detail: m.description, badge: suggested.contains(m) ? 'Método da região' : null),
                        ],
                      );
                      if (picked != null) _selectMethod(CalcMethod.values.firstWhere((m) => m.name == picked));
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      CalculatorLayerPicker(
        fieldId: widget.fieldId,
        analyses: _readAnalyses,
        review: _soilReview!,
        onPicked: _applyLayer,
        onCleared: () => _soilLayerId = null,
      ),
      if (hasSuggestion)
        AppAlert(
          kind: AlertKind.info,
          message:
              'Alvo da calagem preenchido pela cultura ${_suggestion?.cropLabel ?? 'do talhão'}. Fonte: ${_suggestion!.limingSource}',
        ),
      ..._methodGroups(),
      _resultSurface(context),
    ];

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView.separated(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          itemCount: groups.length,
          separatorBuilder: (_, _) => const SizedBox(height: 16),
          itemBuilder: (_, i) => groups[i],
        ),
      ),
    );
  }
}

String _valueWithUnit(Reading r) {
  final value = formatBackendDecimal(r.value);
  return r.unit == null || r.unit!.isEmpty ? value : '$value ${r.unit}';
}

/// Mensagem de erro embaixo do campo, no mesmo desenho do `AppTextField`.
class _InlineError extends StatelessWidget {
  const _InlineError(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(LucideIcons.circleAlert, size: 14, color: AppColors.erroForte),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: AppColors.erroForte, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// O resultado: o número grande, as leituras menores, os avisos do manual e a
/// fita de cálculo (a fórmula com os números do laudo, passo a passo).
class _ReadingView extends StatelessWidget {
  const _ReadingView({required this.reading});

  final CalcReading reading;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final grey = texts.bodySmall?.copyWith(color: AppColors.textoSecundario);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Metric(label: reading.main.label, value: _valueWithUnit(reading.main), large: true),
        if (reading.main.note != null) ...[
          const SizedBox(height: 8),
          Text(reading.main.note!, style: texts.bodyMedium),
        ],
        if (reading.warnings.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final w in reading.warnings) ...[
            AppAlert(kind: AlertKind.warning, message: w),
            const SizedBox(height: 8),
          ],
        ],
        const SizedBox(height: 8),
        for (final r in reading.secondary)
          DetailLine(
            label: r.label,
            value: r.value == null ? (r.note ?? '—') : '${_valueWithUnit(r)}${r.note == null ? '' : '\n${r.note}'}',
          ),
        if (reading.steps.isNotEmpty || reading.methodName != null)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              title: Text('Como foi calculado', style: texts.titleSmall),
              children: [
                if (reading.methodName != null) Text(reading.methodName!, style: texts.titleSmall),
                if (reading.methodFormula != null)
                  Text(reading.methodFormula!, style: texts.bodySmall?.copyWith(fontFamily: 'monospace')),
                if (reading.methodSource != null) Text(reading.methodSource!, style: grey),
                const SizedBox(height: 8),
                for (final s in reading.steps)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.label, style: texts.labelLarge),
                        if (s.formula.isNotEmpty) Text(s.formula, style: texts.bodySmall?.copyWith(fontFamily: 'monospace')),
                        if (s.substitution.isNotEmpty)
                          Text(s.substitution, style: texts.bodySmall?.copyWith(fontFamily: 'monospace')),
                        if (s.result != null)
                          Text('= ${s.result}${s.unit == null ? '' : ' ${s.unit}'}', style: texts.bodyMedium),
                        if (s.reference != null) Text(s.reference!, style: grey),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Folha de escolha única: lista de opções de 56 px, a atual marcada com ícone
/// e texto, e o selo "Método da região" quando o manual indica.
Future<String?> _pick(
  BuildContext context, {
  required String title,
  required List<_Option> options,
  String? current,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) {
      final texts = Theme.of(sheetContext).textTheme;
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Semantics(header: true, child: Text(title, style: texts.titleLarge)),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (options.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text('Lista indisponível no momento.', style: texts.bodyLarge),
                    ),
                  for (final o in options)
                    InkWell(
                      onTap: () => Navigator.of(sheetContext).pop(o.code),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 56),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(o.label, style: texts.titleMedium),
                                    if (o.detail != null)
                                      Text(o.detail!,
                                          style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario)),
                                    if (o.badge != null)
                                      Text(o.badge!,
                                          style: texts.bodySmall?.copyWith(
                                              color: AppColors.marca, fontWeight: FontWeight.w600)),
                                  ],
                                ),
                              ),
                              if (o.code == current) ...[
                                const SizedBox(width: 12),
                                const Icon(LucideIcons.check, size: 20, color: AppColors.marca, semanticLabel: 'Selecionado'),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
