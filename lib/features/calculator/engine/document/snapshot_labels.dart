/// Tradução de `SnapshotLabels.java` (backend, módulo `agrocalculator`).
///
/// Rótulos em pt-BR das chaves gravadas no snapshot, na ordem em que o
/// documento as mostra. É a única tradução das chaves técnicas: o PDF e o CSV
/// leem daqui.
library;

/// Como a unidade de um valor de entrada é descoberta.
enum UnitSource { none, fixed, cationUnit, subsurfaceCalciumUnit, clayUnit }

class InputLabel {
  const InputLabel(this.key, this.label, [this.unitSource = UnitSource.none, this.fixedUnit]);

  /// Rótulo com unidade fixa.
  const InputLabel.fixed(this.key, this.label, String unit) : unitSource = UnitSource.fixed, fixedUnit = unit;

  final String key;
  final String label;
  final UnitSource unitSource;
  final String? fixedUnit;
}

class ResultLabel {
  const ResultLabel(this.path, this.label, this.unit);

  final String path;
  final String label;
  final String? unit;
}

abstract final class SnapshotLabels {
  /// Teores da amostra: na raiz (índices, balanço) ou dentro de "sample" (calagem).
  static const List<InputLabel> sample = [
    InputLabel('calcium', 'Cálcio (Ca)', UnitSource.cationUnit),
    InputLabel('magnesium', 'Magnésio (Mg)', UnitSource.cationUnit),
    InputLabel('potassium', 'Potássio (K)', UnitSource.cationUnit),
    InputLabel('sodium', 'Sódio (Na)', UnitSource.cationUnit),
    InputLabel('aluminum', 'Alumínio (Al)', UnitSource.cationUnit),
    InputLabel('potentialAcidity', 'Acidez potencial (H+Al)', UnitSource.cationUnit),
  ];

  static const List<InputLabel> method = [
    InputLabel('smpIndex', 'Índice SMP'),
    InputLabel('targetPh', 'pH em água desejado'),
    InputLabel.fixed('organicMatterPercent', 'Matéria orgânica (MO)', '%'),
    InputLabel.fixed('targetBaseSaturation', 'Saturação desejada (V2)', '%'),
    InputLabel.fixed('remainingPhosphorus', 'P-remanescente', 'mg/L'),
    InputLabel.fixed('clayPercent', 'Argila (0–20 cm)', '%'),
    InputLabel('clayContent', 'Argila (20–40 cm)', UnitSource.clayUnit),
    InputLabel('crop', 'Cultura'),
    InputLabel('cropCycleType', 'Ciclo da cultura'),
    InputLabel.fixed('maxAluminumSaturation', 'Saturação por Al tolerada (mt)', '%'),
    InputLabel.fixed('requiredCalciumMagnesium', 'Ca+Mg exigido (X)', 'cmolc/dm³'),
    InputLabel.fixed('subsurfaceAluminumSaturation', 'Saturação por Al em 20–40 cm', '%'),
    InputLabel('subsurfaceCalcium', 'Cálcio em 20–40 cm', UnitSource.subsurfaceCalciumUnit),
    InputLabel.fixed('limestonePrnt', 'PRNT do calcário', '%'),
    InputLabel.fixed('areaHectares', 'Área', 'ha'),
  ];

  static const List<InputLabel> application = [
    InputLabel.fixed('incorporationDepthCm', 'Profundidade de incorporação (PF)', 'cm'),
    InputLabel.fixed('coveredSurfacePercent', 'Superfície coberta (SC)', '%'),
  ];

  static const List<InputLabel> price = [
    InputLabel.fixed('pricePerTon', 'Preço do produto', 'R\$/t'),
    InputLabel.fixed('freightPerTon', 'Frete', 'R\$/t'),
  ];

  /// Resultados que o produtor lê primeiro, na ordem do documento; os ausentes no método ficam de fora.
  static const List<ResultLabel> results = [
    ResultLabel('recommendation', 'Gesso', null),
    ResultLabel('dosePerHectareTons', 'Dose de calcário a aplicar', 't/ha'),
    ResultLabel('totalTons', 'Calcário para a área', 't'),
    ResultLabel('lowBuffer.dosePerHectareTons', 'Dose pela MO e pelo Al (solo pouco tamponado)', 't/ha'),
    ResultLabel('dosePerHectareKg', 'Dose de gesso a aplicar', 'kg/ha'),
    ResultLabel('totalKg', 'Gesso para a área', 'kg'),
    ResultLabel('cost.deliveredPricePerTon', 'Preço posto na propriedade', 'R\$/t'),
    ResultLabel('cost.effectiveTonCost', 'Custo da tonelada efetiva', 'R\$/t'),
    ResultLabel('cost.costPerHectare', 'Custo por hectare', 'R\$/ha'),
    ResultLabel('cost.totalCost', 'Custo do talhão', 'R\$'),
    ResultLabel('sumOfBases', 'Soma de bases (SB)', 'cmolc/dm³'),
    ResultLabel('effectiveCec', 'CTC efetiva (t)', 'cmolc/dm³'),
    ResultLabel('totalCec', 'CTC a pH 7,0 (T)', 'cmolc/dm³'),
    ResultLabel('baseSaturation', 'Saturação por bases (V%)', '%'),
    ResultLabel('aluminumSaturation', 'Saturação por alumínio (m%)', '%'),
    ResultLabel('aluminumSaturationClass', 'Classe do m%', null),
    ResultLabel('sodiumSaturation', 'Saturação por sódio (PST)', '%'),
    ResultLabel('sodiumSaturationClass', 'Classe da PST', null),
  ];

  /// Indicadores do balanço de cátions (valor e interpretação), na ordem do visor.
  static const List<ResultLabel> cationBalance = [
    ResultLabel('calciumMagnesiumRatio', 'Relação Ca/Mg', null),
    ResultLabel('calciumPotassiumRatio', 'Relação Ca/K', null),
    ResultLabel('magnesiumPotassiumRatio', 'Relação Mg/K', null),
    ResultLabel('calciumPlusMagnesiumPotassiumRatio', 'Relação (Ca+Mg)/K', null),
    ResultLabel('calciumSaturation', 'Ca na CTC', '%'),
    ResultLabel('magnesiumSaturation', 'Mg na CTC', '%'),
    ResultLabel('potassiumSaturation', 'K na CTC', '%'),
    ResultLabel('potassiumSaturationCerrado', 'K na CTC (Cerrado, Tabela 5A)', '%'),
  ];

  /// Avisos e motivos gravados com o resultado.
  static const List<String> notes = ['recommendationReason', 'lowBufferWarning', 'noTillWarning', 'cropWarnings'];

  static const Map<String, String> recommendation = {
    'RECOMMENDED': 'indicado',
    'NOT_RECOMMENDED': 'não indicado',
    'UNDETERMINED': 'indicação indefinida',
  };

  static const Map<String, String> cycle = {'ANNUAL': 'anual', 'PERENNIAL': 'perene'};
}
