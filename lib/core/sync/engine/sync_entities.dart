/// Como uma entidade do servidor vira linha do aparelho. A ordem da lista é de
/// pai para filho: quando o filho chega, o pai já está no banco.
class SyncEntity {
  const SyncEntity(
    this.path, {
    this.parentPath,
    this.parentKey,
    this.dayKey,
    this.sortKey,
    this.searchKeys = const [],
  });

  final String path;
  final String? parentPath;
  final String? parentKey;
  final String? dayKey;
  final String? sortKey;
  final List<String> searchKeys;
}

const syncEntities = [
  SyncEntity('library', sortKey: 'name', searchKeys: ['name']),
  SyncEntity('producers', sortKey: 'name', searchKeys: ['name', 'email']),
  SyncEntity(
    'farms',
    parentPath: 'producers',
    parentKey: 'producerId',
    sortKey: 'name',
    searchKeys: ['name', 'city'],
  ),
  SyncEntity(
    'fields',
    parentPath: 'farms',
    parentKey: 'farmId',
    sortKey: 'identification',
    searchKeys: ['identification'],
  ),
  SyncEntity('cycles', parentPath: 'fields', parentKey: 'fieldId', dayKey: 'startDate'),
  SyncEntity('operations', parentPath: 'fields', parentKey: 'fieldId', dayKey: 'date'),
  SyncEntity(
    'visits',
    parentPath: 'fields',
    parentKey: 'fieldId',
    dayKey: 'date',
    searchKeys: ['title'],
  ),
  SyncEntity('soil-analyses', parentPath: 'fields', parentKey: 'fieldId', dayKey: 'createdAt'),
  SyncEntity('soil-analysis-layers', parentPath: 'soil-analyses', parentKey: 'analysisId'),
  SyncEntity('soil-calculations', parentPath: 'fields', parentKey: 'fieldId', dayKey: 'createdAt'),
  SyncEntity('reports', dayKey: 'createdAt'),
];

const _accents = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a',
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
  'ç': 'c', 'ñ': 'n',
};

/// Texto em minúsculas e sem acento: "Conceição" é achado digitando "conceicao".
String searchable(String text) => text
    .toLowerCase()
    .split('')
    .map((char) => _accents[char] ?? char)
    .join();
