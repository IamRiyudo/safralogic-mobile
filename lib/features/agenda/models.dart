// Modelos com os campos que o app usa das respostas da API.
// Os nomes seguem os DTOs do backend (OperationResponse, FieldResponse, ...).

double? _num(Object? v) => v is num ? v.toDouble() : double.tryParse('$v');
DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

class Farm {
  const Farm({required this.id, required this.name, this.city, this.state, this.latitude, this.longitude});

  final int id;
  final String name;
  final String? city;
  final String? state;

  /// Sede da fazenda no mapa; nula enquanto não localizada.
  final double? latitude;
  final double? longitude;

  String get place => [city, state].whereType<String>().where((s) => s.isNotEmpty).join(' - ');

  factory Farm.fromJson(Map<String, dynamic> j) => Farm(
        id: j['id'] as int,
        name: (j['name'] ?? '') as String,
        city: j['city'] as String?,
        state: j['state'] as String?,
        latitude: _num(j['latitude']),
        longitude: _num(j['longitude']),
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'city': city, 'state': state, 'latitude': latitude, 'longitude': longitude};
}

class Field {
  const Field({
    required this.id,
    required this.farmId,
    required this.identification,
    this.area,
    this.currentCrop,
    this.soilType,
    this.latitude,
    this.longitude,
  });

  final int id;
  final int farmId;
  final String identification;
  final double? area;
  final String? currentCrop;
  final String? soilType;

  /// Ponto do talhão no mapa: dele o satélite lê o vigor da lavoura.
  final double? latitude;
  final double? longitude;

  bool get hasLocation => latitude != null && longitude != null;

  factory Field.fromJson(Map<String, dynamic> j) => Field(
        id: j['id'] as int,
        farmId: j['farmId'] as int,
        identification: (j['identification'] ?? '') as String,
        area: _num(j['area']),
        currentCrop: j['currentCrop'] as String?,
        soilType: j['soilType'] as String?,
        latitude: _num(j['latitude']),
        longitude: _num(j['longitude']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'farmId': farmId,
        'identification': identification,
        'area': area,
        'currentCrop': currentCrop,
        'soilType': soilType,
        'latitude': latitude,
        'longitude': longitude,
      };
}

enum OperationType {
  planting('PLANTING', 'Plantio'),
  spraying('SPRAYING', 'Pulverização'),
  fertilizing('FERTILIZING', 'Adubação'),
  harvesting('HARVESTING', 'Colheita'),
  liming('LIMING', 'Calagem'),
  other('OTHER', 'Outro');

  const OperationType(this.code, this.label);
  final String code;
  final String label;

  static OperationType parse(Object? v) =>
      values.firstWhere((t) => t.code == v, orElse: () => OperationType.other);
}

class Operation {
  const Operation({
    required this.id,
    required this.fieldId,
    required this.type,
    required this.pending,
    required this.date,
    this.time,
    this.area,
    this.equipment,
    this.operator,
    this.productDescription,
    this.dosage,
    this.cropVariety,
    this.estimatedYield,
    this.grainMoisture,
    this.destination,
    this.cycleId,
    this.cost,
  });

  final int id;
  final int fieldId;

  /// Custo total em R$; nulo quando não foi informado (não é zero).
  final double? cost;

  /// Ciclo da operação. A edição (PUT) precisa devolvê-lo: sem ele o backend
  /// desliga a operação do ciclo.
  final int? cycleId;
  final OperationType type;
  final String? cropVariety;
  final double? estimatedYield;
  final double? grainMoisture;
  final String? destination;
  final bool pending;
  final DateTime date;
  final String? time;
  final double? area;
  final String? equipment;
  final String? operator;
  final String? productDescription;
  final String? dosage;

  factory Operation.fromJson(Map<String, dynamic> j) => Operation(
        id: j['id'] as int,
        fieldId: j['fieldId'] as int,
        type: OperationType.parse(j['type']),
        pending: j['status'] != 'COMPLETED',
        date: _date(j['date']) ?? DateTime(1970),
        time: j['time'] as String?,
        area: _num(j['area']),
        equipment: j['equipment'] as String?,
        operator: j['operator'] as String?,
        productDescription: j['productDescription'] as String?,
        dosage: j['dosage'] as String?,
        cropVariety: j['cropVariety'] as String?,
        estimatedYield: _num(j['estimatedYield']),
        grainMoisture: _num(j['grainMoisture']),
        destination: j['destination'] as String?,
        cycleId: int.tryParse('${j['cycleId']}'),
        cost: _num(j['cost']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'fieldId': fieldId,
        'cycleId': cycleId,
        'cost': cost,
        'type': type.code,
        'status': pending ? 'PENDING' : 'COMPLETED',
        'date': date.toIso8601String().substring(0, 10),
        'time': time,
        'area': area,
        'equipment': equipment,
        'operator': operator,
        'productDescription': productDescription,
        'dosage': dosage,
        'cropVariety': cropVariety,
        'estimatedYield': estimatedYield,
        'grainMoisture': grainMoisture,
        'destination': destination,
      };
}

class Visit {
  const Visit({
    required this.id,
    required this.fieldId,
    required this.title,
    required this.date,
    required this.open,
    this.diagnostico,
    this.atividades,
    this.proximasEtapas,
    this.photoKeys = const [],
    this.diagnosticItems = const [],
  });

  final int id;
  final int fieldId;
  final String title;
  final DateTime date;
  final bool open;
  final String? diagnostico;
  final String? atividades;
  final String? proximasEtapas;

  /// Chaves das fotos no servidor (baixadas por /visits/photos/{chave}).
  final List<String> photoKeys;

  int get photoCount => photoKeys.length;

  final List<DiagnosticItem> diagnosticItems;

  factory Visit.fromJson(Map<String, dynamic> j) => Visit(
        id: j['id'] as int,
        fieldId: j['fieldId'] as int,
        title: (j['title'] ?? '') as String,
        date: _date(j['date']) ?? DateTime(1970),
        open: j['status'] != 'FINALIZED',
        diagnostico: j['diagnostico'] as String?,
        atividades: j['atividades'] as String?,
        proximasEtapas: j['proximasEtapas'] as String?,
        photoKeys: List<String>.from(j['fotos'] as List? ?? const []),
        diagnosticItems: (j['diagnosticItems'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(DiagnosticItem.fromJson)
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'fieldId': fieldId,
        'title': title,
        'date': date.toIso8601String().substring(0, 10),
        'status': open ? 'OPEN' : 'FINALIZED',
        'diagnostico': diagnostico,
        'atividades': atividades,
        'proximasEtapas': proximasEtapas,
        'fotos': photoKeys,
        'diagnosticItems': diagnosticItems.map((d) => d.toJson()).toList(),
      };
}

/// Tipo de item da Biblioteca Agrícola (mesmos rótulos do sistema web).
String libraryTypeLabel(String? type) => switch (type) {
      'PEST' => 'Praga',
      'DISEASE' => 'Doença',
      'DEFICIENCY' => 'Deficiência',
      _ => '',
    };

/// Níveis de severidade de um item diagnóstico.
const severityLevels = ['LEVE', 'MODERADO', 'SEVERO'];

String severityLabel(String nivel) => switch (nivel) {
      'MODERADO' => 'Moderado',
      'SEVERO' => 'Severo',
      _ => 'Leve',
    };

/// Praga, doença ou deficiência cadastrada na Biblioteca Agrícola do usuário.
class LibraryItem {
  const LibraryItem({required this.id, required this.name, this.type});

  final int id;
  final String name;
  final String? type;

  factory LibraryItem.fromJson(Map<String, dynamic> j) => LibraryItem(
        id: j['id'] as int,
        name: (j['name'] ?? '') as String,
        type: j['type'] as String?,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'type': type};
}

/// Item diagnóstico de uma visita: item da biblioteca + severidade.
/// O backend liga o item à biblioteca pelo nome.
class DiagnosticItem {
  const DiagnosticItem({required this.name, required this.nivel, this.type, this.libraryItemId});

  final String name;
  final String nivel;
  final String? type;

  /// Id do item na biblioteca (o do servidor, ou o temporário de um item criado
  /// sem sinal). Vale mais que o nome: sobrevive a um item renomeado em outro aparelho.
  final int? libraryItemId;

  factory DiagnosticItem.fromJson(Map<String, dynamic> j) => DiagnosticItem(
        name: (j['name'] ?? '') as String,
        nivel: (j['nivel'] ?? 'LEVE') as String,
        type: j['type'] as String?,
        libraryItemId: (j['libraryItemId'] ?? j['id']) as int?,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'nivel': nivel,
        'type': type,
        if (libraryItemId != null) 'libraryItemId': libraryItemId,
      };
}
