/// Os métodos da calculadora, na ordem das teclas do web (`metodos.ts`):
/// primeiro o diagnóstico da amostra, depois a correção (calagem e gesso).
///
/// O gesso tem dois manuais (Circular Técnica 32 e Boletim 100) que compartilham
/// a mesma tecla; quem escolhe é o campo `gypsumMethod` do formulário.
enum CalcMethod {
  indices('Índices', 'SB, CTC, V%, m% e PST', 'soil-fertility-indices'),
  balance('Balanço', 'Relações e participação na CTC', 'cation-balance'),
  limingBase('Calagem V%', 'Saturação por bases', 'liming'),
  limingSmp('Calagem SMP', 'Índice SMP (RS e SC)', 'liming-smp'),
  limingMg('Calagem Al/Ca+Mg', '5ª Aproximação (MG)', 'liming-aluminum-calcium-magnesium'),
  gypsum('Gesso', 'Pelo teor de argila', 'gypsum');

  const CalcMethod(this.label, this.description, this._path);

  final String label;
  final String description;
  final String _path;

  /// Código do método de calagem na região (`SoilRegion` do backend) que
  /// corresponde a esta tecla, ou nulo se a tecla não é de calagem.
  String? get regionCode => switch (this) {
        CalcMethod.limingBase => 'LIMING_BASE_SATURATION',
        CalcMethod.limingSmp => 'LIMING_SMP_INDEX',
        CalcMethod.limingMg => 'LIMING_ALUMINUM_CALCIUM_MAGNESIUM',
        _ => null,
      };

  /// Caminho do endpoint (sem prefixo `/fields`): o mesmo para calcular e para
  /// salvar. O gesso pelo Boletim 100 troca o sufixo.
  String path({bool boletim100 = false}) =>
      this == CalcMethod.gypsum && boletim100 ? 'gypsum-boletim-100' : _path;

  /// Cálculo efêmero, só para a prévia (`/agro-calculations/...`).
  String calculatePath({bool boletim100 = false}) => '/agro-calculations/${path(boletim100: boletim100)}';

  /// Cálculo que grava no histórico do talhão; o backend recalcula a entrada.
  String savePath(int fieldId, {bool boletim100 = false}) =>
      '/fields/$fieldId/agro-calculations/${path(boletim100: boletim100)}';
}

/// Rótulo de cada método gravado no histórico (`ROTULO_METODO` do web).
const savedMethodLabels = <String, String>{
  'SOIL_FERTILITY_INDICES': 'Índices do solo',
  'LIMING_BASE_SATURATION': 'Calagem (saturação por bases)',
  'LIMING_SMP_INDEX': 'Calagem (índice SMP)',
  'GYPSUM_CLAY_CONTENT': 'Gessagem (Circular Técnica 32)',
  'CATION_BALANCE': 'Balanço de cátions',
  'LIMING_ALUMINUM_CALCIUM_MAGNESIUM': 'Calagem (Al e Ca+Mg, 5ª Aproximação)',
  'GYPSUM_BOLETIM_100': 'Gessagem (Boletim 100, SP)',
};
