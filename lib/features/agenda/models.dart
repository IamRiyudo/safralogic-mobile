// Modelos com os campos que o app usa das respostas da API.
// Os nomes seguem os DTOs do backend (OperationResponse, FieldResponse, ...).

double? _num(Object? v) => v is num ? v.toDouble() : double.tryParse('$v');
DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

class Farm {
  const Farm({required this.id, required this.name, this.city, this.state});

  final int id;
  final String name;
  final String? city;
  final String? state;

  String get place => [city, state].whereType<String>().where((s) => s.isNotEmpty).join(' - ');

  factory Farm.fromJson(Map<String, dynamic> j) => Farm(
        id: j['id'] as int,
        name: (j['name'] ?? '') as String,
        city: j['city'] as String?,
        state: j['state'] as String?,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'city': city, 'state': state};
}

class Field {
  const Field({
    required this.id,
    required this.farmId,
    required this.identification,
    this.area,
    this.currentCrop,
    this.soilType,
  });

  final int id;
  final int farmId;
  final String identification;
  final double? area;
  final String? currentCrop;
  final String? soilType;

  factory Field.fromJson(Map<String, dynamic> j) => Field(
        id: j['id'] as int,
        farmId: j['farmId'] as int,
        identification: (j['identification'] ?? '') as String,
        area: _num(j['area']),
        currentCrop: j['currentCrop'] as String?,
        soilType: j['soilType'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'farmId': farmId,
        'identification': identification,
        'area': area,
        'currentCrop': currentCrop,
        'soilType': soilType,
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
  });

  final int id;
  final int fieldId;
  final OperationType type;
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
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'fieldId': fieldId,
        'type': type.code,
        'status': pending ? 'PENDING' : 'COMPLETED',
        'date': date.toIso8601String().substring(0, 10),
        'time': time,
        'area': area,
        'equipment': equipment,
        'operator': operator,
        'productDescription': productDescription,
        'dosage': dosage,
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
      };
}
