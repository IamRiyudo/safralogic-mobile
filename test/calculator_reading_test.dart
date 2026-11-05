import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/calculator/calculator_method.dart';
import 'package:safralogic_mobile/features/calculator/calculator_reading.dart';
import 'package:safralogic_mobile/features/calculator/calculator_repository.dart';

// Casos de `leituras.test.ts` do safralogic-frontend
// (src/features/talhoes/calculadora/instrumento/leituras.test.ts) e do
// `resumo` de HistoricoCalculos.tsx; os números chegam do backend como texto e
// não são recalculados.

const _method = {
  'code': 'LIMING_BASE_SATURATION',
  'name': 'Calagem pela saturação por bases',
  'formula': 'NC = (T × (V2 − V1) / 100) × f',
  'source': 'Embrapa (2004)',
};

Map<String, dynamic> _liming() => {
      'currentBaseSaturation': '40.0',
      'targetBaseSaturation': '60.0',
      'totalCec': '10.00',
      'correctionFactor': '1.18',
      'referenceDosePerHectareTons': '2.35',
      'dosePerHectareTons': '3.53',
      'totalTons': '44.13',
      'steps': <Object>[],
      'method': _method,
    };

void main() {
  group('formatBackendDecimal', () {
    test('mantém as casas do backend, com vírgula e ponto de milhar', () {
      expect(formatBackendDecimal('3.00'), '3,00');
      expect(formatBackendDecimal('1011.60'), '1.011,60');
      expect(formatBackendDecimal('8826.00'), '8.826,00');
      expect(formatBackendDecimal('40'), '40');
      expect(formatBackendDecimal(null), '—');
      expect(formatBackendDecimal(''), '—');
    });
  });

  group('calagem', () {
    test('dose a aplicar é o número principal, na escala do backend', () {
      final r = readResult(CalcMethod.limingBase, {..._liming(), 'dosePerHectareTons': '3.00'});
      expect(r.main.label, 'Dose a aplicar');
      expect(r.main.value, '3.00');
      expect(r.main.unit, 't/ha');
      expect(r.main.note, isNull);
    });

    test('dose zero explica que não há calagem a fazer', () {
      final r = readResult(CalcMethod.limingBase, {..._liming(), 'dosePerHectareTons': '0.00'});
      expect(r.main.note, 'A saturação atual já alcança a desejada: não há calagem a fazer.');
    });

    test('mostra o custo por hectare, do talhão e da tonelada efetiva quando há preço', () {
      final r = readResult(CalcMethod.limingBase, {
        ..._liming(),
        'cost': {
          'pricePerTon': '180',
          'freightPerTon': '20',
          'deliveredPricePerTon': '200.00',
          'effectiveTonCost': '250.00',
          'costPerHectare': '706.00',
          'totalCost': '8826.00',
        },
      });
      final rows = [for (final s in r.secondary) (s.label, s.value, s.unit)];
      expect(rows, contains(('Custo por hectare', '706.00', 'R\$/ha')));
      expect(rows, contains(('Custo do talhão', '8826.00', 'R\$')));
      expect(rows, contains(('Custo da tonelada efetiva', '250.00', 'R\$/t')));
      expect(readResult(CalcMethod.limingBase, _liming()).secondary.any((s) => s.label == 'Custo por hectare'), isFalse);
    });

    test('sem área, o total diz o que falta', () {
      final data = _liming()..remove('totalTons');
      final total = readResult(CalcMethod.limingBase, data).secondary.firstWhere((s) => s.label == 'Total do talhão');
      expect(total.value, isNull);
      expect(total.note, 'informe a área');
    });

    test('aviso de região vem para a tela; sem aviso, lista vazia', () {
      expect(readResult(CalcMethod.limingBase, {..._liming(), 'regionWarning': 'Método do Cerrado.'}).warnings,
          ['Método do Cerrado.']);
      expect(readResult(CalcMethod.limingBase, _liming()).warnings, isEmpty);
    });
  });

  test('SMP junta os três avisos, sem os vazios', () {
    final r = readResult(CalcMethod.limingSmp, {
      'smpIndex': '5.7',
      'tabulatedDoseTons': '4.0',
      'referenceDosePerHectareTons': '5.00',
      'dosePerHectareTons': '5.00',
      'regionWarning': null,
      'lowBufferWarning': 'Solo pouco tamponado.',
      'noTillWarning': 'Plantio direto: Tabela 5.3.',
      'method': _method,
    });
    expect(r.warnings, ['Solo pouco tamponado.', 'Plantio direto: Tabela 5.3.']);
  });

  test('gesso não indicado não sugere aplicar', () {
    final base = {'dosePerHectareKg': '1750', 'recommendationReason': 'm abaixo do limite', 'method': _method};
    final no = readResult(CalcMethod.gypsum, {...base, 'recommendation': 'NOT_RECOMMENDED'});
    expect(no.main.label, 'Dose de gesso, caso decida aplicar');
    expect(no.main.note, 'Gessagem não indicada: m abaixo do limite');
    final yes = readResult(CalcMethod.gypsum, {...base, 'recommendation': 'RECOMMENDED'});
    expect(yes.main.label, 'Dose de gesso');
    expect(yes.main.unit, 'kg/ha');
  });

  test('índices sem alumínio nem sódio dizem o que exigem do laudo', () {
    final r = readResult(CalcMethod.indices, {
      'sumOfBases': '4.00',
      'totalCec': '10.00',
      'baseSaturation': '40.00',
      'method': _method,
    });
    expect(r.main.value, '40.00');
    expect(r.secondary.firstWhere((s) => s.label == 'CTC efetiva (t)').note, 'exige o alumínio trocável no laudo');
    expect(r.secondary.firstWhere((s) => s.label == 'Saturação por sódio (PST)').note, 'exige o sódio no laudo');
  });

  test('balanço escreve a faixa e a classe de cada relação', () {
    Map<String, dynamic> ind(String cls, num v) =>
        {'value': v, 'interpretation': cls, 'adequateLowerBound': 2, 'adequateUpperBound': 5};
    final r = readResult(CalcMethod.balance, {
      'calciumMagnesiumRatio': ind('ADEQUATE', 3),
      'calciumPotassiumRatio': ind('ABOVE_RANGE', 30),
      'magnesiumPotassiumRatio': ind('ADEQUATE', 3),
      'calciumPlusMagnesiumPotassiumRatio': ind('ADEQUATE', 3),
      'calciumSaturation': ind('ADEQUATE', 3),
      'magnesiumSaturation': ind('ADEQUATE', 3),
      'potassiumSaturation': ind('BELOW_RANGE', 1),
      'method': _method,
    });
    expect(r.main.note, 'adequado, faixa 2 a 5');
    expect(r.secondary.first.note, 'acima da faixa de 2 a 5');
    expect(r.secondary.last.note, 'abaixo da faixa de 2 a 5%');
  });

  group('resumo do histórico', () {
    test('calagem: duas casas, como no visor', () {
      expect(savedSummary('LIMING_SMP_INDEX', {'dosePerHectareTons': 1.1}), (value: '1,10', unit: 't/ha de calcário'));
    });

    test('gesso, balanço e índices', () {
      expect(savedSummary('GYPSUM_BOLETIM_100', {'dosePerHectareKg': '2400'}), (value: '2.400', unit: 'kg/ha de gesso'));
      expect(savedSummary('CATION_BALANCE', {'calciumMagnesiumRatio': {'value': '2.456'}}),
          (value: '2,5', unit: 'de relação Ca/Mg'));
      expect(savedSummary('SOIL_FERTILITY_INDICES', {'baseSaturation': '41.20'}),
          (value: '41,20', unit: '% de saturação por bases'));
    });
  });

  group('página do histórico', () {
    // O backend usa PageSerializationMode.VIA_DTO: os totais vêm em "page".
    test('lê o formato VIA_DTO, com os totais dentro de page', () {
      final page = parseHistoryPage({
        'content': [
          {'id': 1, 'method': 'GYPSUM_CLAY_CONTENT', 'result': {}, 'createdAt': '2026-11-05T14:32:00'},
        ],
        'page': {'size': 20, 'number': 0, 'totalElements': 45, 'totalPages': 3},
      });
      expect(page.items.single.methodLabel, 'Gessagem (Circular Técnica 32)');
      expect(page.totalElements, 45);
      expect(page.isLast, isFalse);
    });

    test('na última página não há "carregar mais"; o formato antigo também vale', () {
      expect(
        parseHistoryPage({'content': [], 'page': {'number': 2, 'totalElements': 45, 'totalPages': 3}}).isLast,
        isTrue,
      );
      expect(parseHistoryPage({'content': [], 'number': 0, 'totalElements': 45, 'totalPages': 3}).isLast, isFalse);
    });
  });
}
