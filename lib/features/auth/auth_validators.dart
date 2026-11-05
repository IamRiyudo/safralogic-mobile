/// Regras e mensagens dos formulários de entrada, iguais às do sistema web.
library;

final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
final _strongPassword = RegExp(
  r'^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)(?=.*[@$!%*?&])[A-Za-z\d@$!%*?&]{8,}$',
);
final _resetCode = RegExp(r'^\d{6}$');

String? requireUsername(String value) =>
    value.trim().isEmpty ? 'Digite o seu usuário.' : null;

String? requirePassword(String value) =>
    value.isEmpty ? 'Digite a sua senha.' : null;

String? validateEmail(String value) {
  final email = value.trim();
  if (email.isEmpty) return 'Digite o seu e-mail.';
  if (!_email.hasMatch(email)) {
    return 'Confira o e-mail: precisa ter @ e o domínio, como nome@fazenda.com.br.';
  }
  return null;
}

String? validateResetCode(String value) => _resetCode.hasMatch(value)
    ? null
    : 'Digite os 6 números do código que chegou no seu e-mail.';

/// A redefinição por código aceita 6 caracteres (ResetPasswordRequest no backend).
String? validateResetPassword(String value) =>
    value.length < 6 ? 'Use pelo menos 6 caracteres.' : null;

String? validateStrongPassword(String value) {
  if (value.length < 8) return 'Use pelo menos 8 caracteres.';
  if (!_strongPassword.hasMatch(value)) {
    return 'Use letra maiúscula, minúscula, número e um destes símbolos: @ \$ ! % * ? &';
  }
  return null;
}

String? validateTemporaryPassword(String value) =>
    value.isEmpty ? 'Digite a senha temporária que chegou por e-mail.' : null;

String? validatePasswordConfirmation(String value, String newPassword) {
  if (value.isEmpty) return 'Digite a nova senha de novo, para conferir.';
  if (value != newPassword) {
    return 'As duas senhas novas estão diferentes. Digite igual nos dois campos.';
  }
  return null;
}
