import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../core/auth/auth_service.dart';
import 'auth_parts.dart';
import 'auth_validators.dart';

/// Troca a senha com o código de 6 números que chegou por e-mail.
class ResetPasswordPage extends StatefulWidget {
  const ResetPasswordPage({super.key, required this.email});

  final String email;

  @override
  State<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends State<ResetPasswordPage> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmation = TextEditingController();

  bool _submitting = false;
  bool _done = false;
  String? _failure;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _newPassword.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_form.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _failure = null;
    });
    try {
      await AppScope.of(context).auth.service.resetPassword(
            email: _email.text.trim(),
            code: _code.text,
            newPassword: _newPassword.text,
          );
      if (mounted) setState(() => _done = true);
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      if (mounted) Navigator.of(context).pop();
      return;
    } on OfflineException {
      _fail(authOfflineMessage);
    } on TooManyAttemptsException {
      _fail(authTooManyAttemptsMessage);
    } on AuthRequestException catch (e) {
      _fail(e.serverMessage ?? authGenericMessage);
    } on Exception {
      _fail(authGenericMessage);
    }
    if (mounted) setState(() => _submitting = false);
  }

  void _fail(String failure) {
    if (mounted) setState(() => _failure = failure);
  }

  @override
  Widget build(BuildContext context) {
    if (_done) {
      return const AuthFormPage(
        title: 'Senha redefinida',
        child: AuthAlert(
          kind: AuthAlertKind.success,
          message: 'Pronto! Voltando para o login...',
        ),
      );
    }

    final failure = _failure;
    return AuthFormPage(
      title: 'Redefinir senha',
      subtitle: 'Digite o código de 6 dígitos que enviamos por e-mail e escolha a nova senha.',
      child: AutofillGroup(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (failure != null) ...[
                AuthAlert(message: failure),
                const SizedBox(height: 20),
              ],
              AuthField(
                label: 'E-mail',
                controller: _email,
                validator: validateEmail,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
              ),
              const SizedBox(height: 20),
              AuthField(
                label: 'Código de 6 dígitos',
                controller: _code,
                validator: validateResetCode,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
              ),
              const SizedBox(height: 20),
              AuthField(
                label: 'Nova senha',
                controller: _newPassword,
                validator: validateResetPassword,
                obscure: true,
                autofillHints: const [AutofillHints.newPassword],
              ),
              const SizedBox(height: 20),
              AuthField(
                label: 'Confirmar nova senha',
                controller: _confirmation,
                validator: (value) =>
                    validatePasswordConfirmation(value, _newPassword.text),
                obscure: true,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.newPassword],
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 20),
              AuthSubmitButton(
                label: _submitting ? 'Redefinindo...' : 'Redefinir senha',
                loading: _submitting,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
