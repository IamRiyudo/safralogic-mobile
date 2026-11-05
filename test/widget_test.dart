import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/auth/auth_user.dart';

// Token de exemplo (assinatura falsa): só o conteúdo importa para estes testes.
// payload: {"sub":"u-1","name":"Maria Souza","email":"maria@exemplo.com",
//           "realm_access":{"roles":["AGRONOMO","offline_access"]}}
const _token =
    'eyJhbGciOiJub25lIn0.'
    'eyJzdWIiOiJ1LTEiLCJuYW1lIjoiTWFyaWEgU291emEiLCJlbWFpbCI6Im1hcmlhQGV4ZW1wbG8uY29tIiwicmVhbG1fYWNjZXNzIjp7InJvbGVzIjpbIkFHUk9OT01PIiwib2ZmbGluZV9hY2Nlc3MiXX19.'
    'x';

void main() {
  test('lê nome, e-mail e papéis do token do Keycloak', () {
    final user = AuthUser.fromTokens(accessToken: _token, idToken: _token);

    expect(user.id, 'u-1');
    expect(user.firstName, 'Maria');
    expect(user.email, 'maria@exemplo.com');
    expect(user.isAgronomo, isTrue);
  });

  test('token malformado não quebra o app', () {
    final user = AuthUser.fromTokens(accessToken: 'invalido');

    expect(user.id, '');
    expect(user.isAgronomo, isFalse);
  });
}
