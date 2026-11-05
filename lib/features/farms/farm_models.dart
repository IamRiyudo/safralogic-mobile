/// Fazenda completa (`FarmResponse`). O app já tem `Farm` na agenda, só com o
/// que a agenda usa; aqui entram o produtor, a contagem de talhões e a
/// localização.
class FarmDetails {
  const FarmDetails({
    required this.id,
    required this.name,
    required this.city,
    required this.state,
    required this.producerId,
    this.fieldCount = 0,
    this.latitude,
    this.longitude,
  });

  final int id;
  final String name;
  final String city;
  final String state;
  final int producerId;
  final int fieldCount;
  final double? latitude;
  final double? longitude;

  bool get hasLocation => latitude != null && longitude != null;

  String get place => '$city, $state';

  factory FarmDetails.fromJson(Map<String, dynamic> j) => FarmDetails(
        id: (j['id'] as num).toInt(),
        name: (j['name'] ?? '') as String,
        city: (j['city'] ?? '') as String,
        state: (j['state'] ?? '') as String,
        producerId: (j['producerId'] as num).toInt(),
        fieldCount: (j['fieldCount'] as num?)?.toInt() ?? 0,
        latitude: (j['latitude'] as num?)?.toDouble(),
        longitude: (j['longitude'] as num?)?.toDouble(),
      );
}
