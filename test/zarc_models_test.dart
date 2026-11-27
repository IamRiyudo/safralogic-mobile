import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/zarc/planting_window_models.dart';

List<int> risks(Map<int, int> at) => [for (var i = 1; i <= 36; i++) at[i] ?? 0];

Map<String, dynamic> window({
  String status = 'AVAILABLE',
  String? source = 'LAB_REPORT',
  List<Map<String, dynamic>>? crops,
}) => {
  'status': status,
  'cropText': 'Soja',
  'municipality': {'ibgeCode': 3170206, 'name': 'Uberlândia', 'uf': 'MG'},
  'soilSource': source,
  'crops': crops ??
      [
        {
          'crop': 'Soja',
          'safra': '2026/2027',
          'ordinance': 'Port.398_de_11-11-2026',
          'soilGroup': {'code': 2, 'label': 'Solo tipo 2'},
          'cycles': [
            {'cycleCode': 1, 'cycleLabel': 'Grupo I', 'decendios': risks({29: 20, 30: 20, 31: 30, 32: 30, 33: 40})},
            {'cycleCode': 2, 'cycleLabel': 'Grupo II', 'decendios': risks({})},
          ],
        },
      ],
  'soilOptions': [
    {'code': 1, 'label': 'Solo tipo 1'},
    {'code': 2, 'label': 'Solo tipo 2'},
  ],
  'profile': {'management': 'SEQUEIRO', 'managementLevel': null, 'saved': false, 'soilCode': null},
};

void main() {
  test('lê a janela com culturas, ciclos e 36 decêndios', () {
    final w = PlantingWindow.fromJson(window());
    expect(w.status, PlantingWindowStatus.available);
    expect(w.crops.single.cycles.first.risks.length, 36);
    expect(w.crops.single.cycles.first.risks[28], 20);
    expect(w.municipalityText, 'Uberlândia (MG)');
    expect(w.soilOptions.length, 2);
  });

  test('status que o app não conhece não derruba a tela', () {
    expect(PlantingWindow.fromJson(window(status: 'OUTRO')).status, PlantingWindowStatus.unknown);
  });

  test('decêndio da data: 1 a 10, 11 a 20 e o resto do mês', () {
    expect(decendiumOf(DateTime(2026, 1, 1)), 1);
    expect(decendiumOf(DateTime(2026, 1, 10)), 1);
    expect(decendiumOf(DateTime(2026, 1, 11)), 2);
    expect(decendiumOf(DateTime(2026, 1, 31)), 3);
    expect(decendiumOf(DateTime(2026, 11, 27)), 33);
    expect(decendiumOf(DateTime(2026, 12, 31)), 36);
  });

  test('decêndio escrito e nome curto', () {
    expect(describeDecendium(32), 'Novembro, de 11 a 20');
    expect(describeDecendium(33), 'Novembro, do dia 21 ao fim do mês');
    expect(describeDecendium(1), 'Janeiro, de 1 a 10');
  });

  test('risco sempre em palavras', () {
    expect(riskText(0), 'sem indicação de plantio');
    expect(riskText(30), 'risco de perda de 30%');
    expect(riskSentence(0), 'Sem indicação de plantio');
    expect(riskSentence(20), 'Risco de perda de 20%');
  });

  test('faixas do grupo, como no web', () {
    final c = PlantingWindow.fromJson(window()).crops.single.cycles;
    expect(c[0].rangesText, '20% de 11/out a 31/out; 30% até 20/nov; 40% até 30/nov');
    expect(c[1].rangesText, 'Sem indicação de plantio');
  });

  test('portaria e safra escritas', () {
    expect(portariaText('Port.398_de_11-11-2026'), 'Portaria 398, de 11/11/2026');
    expect(portariaText('Outra'), 'Outra');
    expect(safraText('2026/2027'), 'safra 2026/2027');
    expect(safraText('PERENE'), 'cultura perene');
  });

  test('origem do solo', () {
    expect(PlantingWindow.fromJson(window()).soilOriginText, 'Calculado do laudo de solo, camada de 0 a 40 cm.');
    expect(PlantingWindow.fromJson(window(source: 'SAVED')).soilOriginText, 'Escolhido por você e salvo no talhão.');
    expect(PlantingWindow.fromJson(window(source: 'INFORMED')).soilOriginText, 'Escolhido por você.');
  });

  test('manejo escrito', () {
    expect(managementText('IRRIGADO'), 'Irrigado');
    expect(managementText('SEQUEIRO'), 'Sequeiro');
  });
}
