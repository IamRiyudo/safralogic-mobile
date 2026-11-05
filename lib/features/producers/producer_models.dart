/// Produtor como o backend devolve (`ProducerResponse`). O documento chega
/// mascarado (LGPD): serve para mostrar o tipo, nunca para reenviar.
class Producer {
  const Producer({
    required this.id,
    required this.name,
    required this.email,
    this.whatsapp,
    this.documentType,
    this.farmCount = 0,
  });

  final int id;
  final String name;
  final String email;
  final String? whatsapp;

  /// `CPF` ou `CNPJ`.
  final String? documentType;
  final int farmCount;

  String get documentLabel => switch (documentType) {
        'CPF' => 'CPF',
        'CNPJ' => 'CNPJ',
        _ => 'Não informado',
      };

  factory Producer.fromJson(Map<String, dynamic> j) => Producer(
        id: (j['id'] as num).toInt(),
        name: (j['name'] ?? '') as String,
        email: (j['email'] ?? '') as String,
        whatsapp: _blankToNull(j['whatsapp']),
        documentType: j['documentType'] as String?,
        farmCount: (j['farmCount'] as num?)?.toInt() ?? 0,
      );
}

String? _blankToNull(Object? v) => v is String && v.trim().isNotEmpty ? v : null;

/// CPF ou CNPJ com os dígitos verificadores certos. O servidor confere de novo, mas
/// aqui a pessoa corrige na hora, sem esperar o envio.
bool isValidDocument(String raw) {
  final d = raw.replaceAll(RegExp(r'\D'), '');
  if (d.length != 11 && d.length != 14) return false;
  if (RegExp(r'^(\d)\1+$').hasMatch(d)) return false;
  final digits = d.split('').map(int.parse).toList();
  int check(int length, List<int> weights) {
    var sum = 0;
    for (var i = 0; i < length; i++) {
      sum += digits[i] * weights[i];
    }
    final rest = sum % 11;
    return rest < 2 ? 0 : 11 - rest;
  }

  if (d.length == 11) {
    return check(9, [10, 9, 8, 7, 6, 5, 4, 3, 2]) == digits[9] &&
        check(10, [11, 10, 9, 8, 7, 6, 5, 4, 3, 2]) == digits[10];
  }
  return check(12, [5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2]) == digits[12] &&
      check(13, [6, 5, 4, 3, 2, 9, 8, 7, 6, 5, 4, 3, 2]) == digits[13];
}

/// "12345678909" -> "123.456.789-09"; 14 dígitos viram CNPJ; o resto passa.
String formatDocument(String raw) {
  final d = raw.replaceAll(RegExp(r'\D'), '');
  if (d.length == 11) {
    return '${d.substring(0, 3)}.${d.substring(3, 6)}.${d.substring(6, 9)}-${d.substring(9)}';
  }
  if (d.length == 14) {
    return '${d.substring(0, 2)}.${d.substring(2, 5)}.${d.substring(5, 8)}/${d.substring(8, 12)}-${d.substring(12)}';
  }
  return raw;
}
