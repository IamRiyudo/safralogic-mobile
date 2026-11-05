import '../../core/format.dart';

/// Nomes dos campos como a pessoa os lê. Campo fora da lista vira texto legível
/// a partir do próprio nome técnico ("plannedArea" vira "Planned area" só em último
/// caso; os campos que o app edita estão todos aqui).
const _labels = {
  'title': 'Título',
  'name': 'Nome',
  'identification': 'Identificação',
  'date': 'Data',
  'time': 'Hora',
  'startTime': 'Hora de início',
  'endTime': 'Hora de término',
  'type': 'Tipo',
  'status': 'Situação',
  'area': 'Área',
  'areaHa': 'Área em hectares',
  'operator': 'Operador',
  'notes': 'Observações',
  'note': 'Observação',
  'description': 'Descrição',
  'fieldId': 'Talhão',
  'farmId': 'Fazenda',
  'producerId': 'Produtor',
  'cycleId': 'Safra',
  'crop': 'Cultura',
  'cultivar': 'Cultivar',
  'phone': 'Telefone',
  'email': 'E-mail',
  'city': 'Cidade',
  'state': 'Estado',
  'address': 'Endereço',
  'cpf': 'CPF',
  'cnpj': 'CNPJ',
  'document': 'Documento',
  'productivity': 'Produtividade',
  'sowingDate': 'Data de plantio',
  'harvestDate': 'Data de colheita',
  'depth': 'Profundidade',
  'ph': 'pH',
  'method': 'Método',
  'methodName': 'Método',
};

String fieldLabel(String field) {
  final known = _labels[field];
  if (known != null) return known;
  final spaced = field
      .replaceAllMapped(RegExp(r'(?<=[a-z0-9])(?=[A-Z])'), (_) => ' ')
      .replaceAll('_', ' ')
      .toLowerCase();
  return spaced.isEmpty ? field : '${spaced[0].toUpperCase()}${spaced.substring(1)}';
}

/// O valor como se lê na tela: data em dia/mês/ano, número com vírgula, sim/não.
String fieldValueText(Object? value) {
  return switch (value) {
    null => 'Sem valor',
    true => 'Sim',
    false => 'Não',
    final num n => formatNumber(n),
    final String s when s.trim().isEmpty => 'Sem valor',
    final String s => localizeDates(s),
    final List<Object?> l when l.isEmpty => 'Sem valor',
    final List<Object?> l => l.map(fieldValueText).join(', '),
    final Map<Object?, Object?> m => m.entries.map((e) => '${fieldLabel('${e.key}')}: ${fieldValueText(e.value)}').join(', '),
    final other => '$other',
  };
}
