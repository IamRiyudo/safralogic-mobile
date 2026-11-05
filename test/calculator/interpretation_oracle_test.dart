import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/engine/core/java_decimal.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/simple_enums.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/soil_region.dart';
import 'package:safralogic_mobile/features/calculator/engine/enums/units.dart';
import 'package:safralogic_mobile/features/calculator/engine/model/interpretation_models.dart';
import 'package:safralogic_mobile/features/calculator/engine/service/soil_interpretation_service.dart';

/// Oráculo das tabelas de interpretação: os limites das classes dos manuais,
/// lidos na página e portados do `SoilInterpretationServiceTest` do backend.
/// Teor em cmolc/dm3, como a camada guarda.
JavaDecimal? d(String? s) => s == null ? null : JavaDecimal.parse(s);

void main() {
  const service = SoilInterpretationService();

  AttributeInterpretation interpret(
    SoilRegion region,
    String? crop,
    String? ca,
    String? mg,
    String? k,
    String? al,
    String hAl,
    InterpretedAttribute attribute, {
    int? depth = 0,
    Map<InterpretedAttribute, PrintedContent> printed = const {},
  }) {
    final result = service.interpret(
      SoilInterpretationRequest(
        region: region,
        depthFromCm: depth,
        crop: crop,
        calcium: d(ca),
        magnesium: d(mg),
        potassium: d(k),
        aluminum: d(al),
        potentialAcidity: d(hAl),
        printed: printed,
      ),
    );
    return result.attributes.firstWhere((a) => a.attribute == attribute);
  }

  group('Cerrado: Sousa & Lobato (eds.), 2. ed., Embrapa, 2004, Anexo 6', () {
    test('Tabela 3, Ca: < 1,5 Baixo; 1,5 a 7,0 Adequado; > 7,0 Alto', () {
      const cases = {'1.49': 'Baixo', '1.5': 'Adequado', '7.0': 'Adequado', '7.01': 'Alto'};
      for (final e in cases.entries) {
        final ca = interpret(SoilRegion.cerrado, 'Soja', e.key, '1', '0.2', null, '3', InterpretedAttribute.calcium);
        expect(ca.className, e.value, reason: 'Ca ${e.key}');
        expect(ca.scale, ['Baixo', 'Adequado', 'Alto']);
      }
    });

    test('Tabela 3, Mg: < 0,5 Baixo; 0,5 a 2,0 Adequado; > 2,0 Alto', () {
      const cases = {'0.49': 'Baixo', '0.5': 'Adequado', '2.0': 'Adequado', '2.01': 'Alto'};
      for (final e in cases.entries) {
        expect(
          interpret(SoilRegion.cerrado, 'Soja', '2', e.key, '0.2', null, '3', InterpretedAttribute.magnesium).className,
          e.value,
        );
      }
    });

    test('Tabela 4: o Ca abaixo de 20 cm tem outras faixas; o Mg só vale em 0-20 cm', () {
      final ca = interpret(
        SoilRegion.cerrado,
        'Soja',
        '0.3',
        '0.2',
        '0.1',
        '0.5',
        '3',
        InterpretedAttribute.calcium,
        depth: 20,
      );
      expect(ca.className, 'Baixo');
      expect(ca.scale, ['Muito baixo', 'Baixo', 'Adequado']);
      final mg = interpret(
        SoilRegion.cerrado,
        'Soja',
        '0.3',
        '0.2',
        '0.1',
        '0.5',
        '3',
        InterpretedAttribute.magnesium,
        depth: 20,
      );
      expect(mg.status, InterpretationStatus.notAvailable);
    });

    test('Tabela 12: K impresso 16 mg/dm³ com CTC < 4 é Médio (16 a 30)', () {
      final k = interpret(
        SoilRegion.cerrado,
        'Soja',
        '0.5',
        '0.2',
        '0.0409',
        null,
        '2.0',
        InterpretedAttribute.potassium,
        printed: {InterpretedAttribute.potassium: PrintedContent(d('16'), InterpretationUnit.mgDm3)},
      );
      expect(k.className, 'Médio');
      expect(k.value.toString(), '16');
    });

    test('Tabela 12: K de cmolc x 391 (CTC >= 4): 24,98 Baixo; 25,02 Médio; 78,2 Adequado; 82,1 Alto', () {
      const cases = {'0.0639': 'Baixo', '0.0640': 'Médio', '0.2': 'Adequado', '0.21': 'Alto'};
      for (final e in cases.entries) {
        final k = interpret(SoilRegion.cerrado, 'Soja', '3', '1', e.key, null, '3', InterpretedAttribute.potassium);
        expect(k.className, e.value, reason: 'K ${e.key}');
        expect(k.assumptions.any((a) => a.contains('391')), isTrue);
      }
    });

    test('Tabela 9, V%: 20 Baixo; 21 Médio; 60 Adequado; 70 Alto; 71 Muito alto', () {
      const cases = [
        ['2', '8', 'Baixo'],
        ['2.1', '7.9', 'Médio'],
        ['6', '4', 'Adequado'],
        ['7', '3', 'Alto'],
        ['7.1', '2.9', 'Muito alto'],
      ];
      for (final c in cases) {
        expect(
          interpret(
            SoilRegion.cerrado,
            'Soja',
            c[0],
            '0',
            '0',
            null,
            c[1],
            InterpretedAttribute.baseSaturation,
          ).className,
          c[2],
        );
      }
    });
  });

  group('Minas Gerais: 5ª Aproximação (CFSEMG, 1999), Quadros 5.2 e 5.3', () {
    test('Quadro 5.2, Ca: 0,40 Muito baixo ... 4,01 Muito bom', () {
      const cases = {
        '0.40': 'Muito baixo',
        '0.41': 'Baixo',
        '1.20': 'Baixo',
        '1.21': 'Médio',
        '2.40': 'Médio',
        '2.41': 'Bom',
        '4.00': 'Bom',
        '4.01': 'Muito bom',
      };
      for (final e in cases.entries) {
        expect(
          interpret(
            SoilRegion.minasGerais,
            'Soja',
            e.key,
            '1',
            '0.2',
            null,
            '3',
            InterpretedAttribute.calcium,
          ).className,
          e.value,
          reason: 'Ca ${e.key}',
        );
      }
    });

    test('Quadro 5.2, Mg: 0,15 Muito baixo; 0,16 Baixo; 1,50 Bom; 1,51 Muito bom', () {
      const cases = {
        '0.15': 'Muito baixo',
        '0.16': 'Baixo',
        '0.45': 'Baixo',
        '0.46': 'Médio',
        '1.50': 'Bom',
        '1.51': 'Muito bom',
      };
      for (final e in cases.entries) {
        expect(
          interpret(
            SoilRegion.minasGerais,
            'Soja',
            '2',
            e.key,
            '0.2',
            null,
            '3',
            InterpretedAttribute.magnesium,
          ).className,
          e.value,
        );
      }
    });
  });

  group('São Paulo: Boletim 100 (IAC), 2. ed., 1996, Quadros 4.2 e 4.3 (mmolc/dm³)', () {
    test('Quadro 4.3, Ca em cmolc convertido: 0,3 Baixo; 0,35 Médio; 0,7 Médio; 0,71 Alto', () {
      const cases = {'0.3': 'Baixo', '0.35': 'Médio', '0.7': 'Médio', '0.71': 'Alto'};
      for (final e in cases.entries) {
        final ca = interpret(SoilRegion.saoPaulo, 'Soja', e.key, '1', '0.2', null, '3', InterpretedAttribute.calcium);
        expect(ca.className, e.value, reason: 'Ca ${e.key}');
        expect(ca.unit, InterpretationUnit.mmolcDm3);
      }
    });

    test('Quadro 4.2, V%: 25 Muito baixa; 26 Baixa; 70 Média; 90 Alta; 91 Muito alta', () {
      const cases = [
        ['2.5', '7.5', 'Muito baixa'],
        ['2.6', '7.4', 'Baixa'],
        ['7', '3', 'Média'],
        ['9', '1', 'Alta'],
        ['9.1', '0.9', 'Muito alta'],
      ];
      for (final c in cases) {
        expect(
          interpret(
            SoilRegion.saoPaulo,
            'Soja',
            c[0],
            '0',
            '0',
            null,
            c[1],
            InterpretedAttribute.baseSaturation,
          ).className,
          c[2],
        );
      }
    });

    test('o Boletim não classifica o m%', () {
      final m = interpret(
        SoilRegion.saoPaulo,
        'Soja',
        '1',
        '0',
        '0',
        '0.2',
        '3',
        InterpretedAttribute.aluminumSaturation,
      );
      expect(m.status, InterpretationStatus.notAvailable);
    });
  });

  group('RS e SC: Manual de calagem e adubação (CQFS-RS/SC, 2016), Tabela 6.11', () {
    test('Ca: < 2,0 Baixo; 2,0 a 4,0 Médio; > 4,0 Alto', () {
      const cases = {'1.99': 'Baixo', '2.0': 'Médio', '4.0': 'Médio', '4.01': 'Alto'};
      for (final e in cases.entries) {
        expect(
          interpret(SoilRegion.south, 'Soja', e.key, '1', '0.2', null, '3', InterpretedAttribute.calcium).className,
          e.value,
        );
      }
    });

    test('Mg: < 0,5 Baixo; 0,5 a 1,0 Médio; > 1,0 Alto', () {
      const cases = {'0.49': 'Baixo', '0.5': 'Médio', '1.0': 'Médio', '1.01': 'Alto'};
      for (final e in cases.entries) {
        expect(
          interpret(SoilRegion.south, 'Soja', '3', e.key, '0.2', null, '3', InterpretedAttribute.magnesium).className,
          e.value,
        );
      }
    });

    test('o manual não classifica V% nem m%', () {
      expect(
        interpret(SoilRegion.south, 'Soja', '3', '1', '0.2', '0.2', '3', InterpretedAttribute.baseSaturation).status,
        InterpretationStatus.notAvailable,
      );
    });
  });

  group('Regras comuns', () {
    test('região indefinida: nenhuma classe, com o motivo', () {
      final ca = interpret(SoilRegion.undefined, 'Soja', '3', '1', '0.2', null, '3', InterpretedAttribute.calcium);
      expect(ca.status, InterpretationStatus.notAvailable);
      expect(ca.reason, contains('não há tabela para classificar'));
    });

    test('profundidade desconhecida lê a camada de 0-20 cm e diz', () {
      final ca = interpret(
        SoilRegion.cerrado,
        'Soja',
        '3',
        '1',
        '0.2',
        null,
        '3',
        InterpretedAttribute.calcium,
        depth: null,
      );
      expect(ca.assumptions, contains('Profundidade não informada: usada a tabela da camada de 0 a 20 cm.'));
    });

    test('a posição na escala começa em 1', () {
      final ca = interpret(SoilRegion.cerrado, 'Soja', '8', '1', '0.2', null, '3', InterpretedAttribute.calcium);
      expect(ca.position, 3);
      expect(ca.className, 'Alto');
    });
  });
}
