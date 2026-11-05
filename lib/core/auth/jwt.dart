import 'dart:convert';

/// Lê o conteúdo (payload) de um JWT sem validar a assinatura.
/// Serve só para mostrar nome e e-mail na tela; quem valida o token é o backend.
Map<String, dynamic> decodeJwtPayload(String token) {
  final parts = token.split('.');
  if (parts.length != 3) return const {};
  try {
    final normalized = base64Url.normalize(parts[1]);
    final json = utf8.decode(base64Url.decode(normalized));
    final payload = jsonDecode(json);
    return payload is Map<String, dynamic> ? payload : const {};
  } on FormatException {
    return const {};
  }
}
