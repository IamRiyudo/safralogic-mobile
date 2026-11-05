import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/auth/auth_service.dart';
import 'auth_parts.dart';
import 'auth_validators.dart';

/// Primeiro acesso: troca a senha temporária pela definitiva.
///
/// Vinda do login, a senha temporária já é conhecida e fica só em memória. O
/// campo aparece apenas se o servidor recusar essa senha.
class DefinePasswordPage extends StatefulWidget {
  const DefinePasswordPage({
    super.key,
    required this.userId,
    required this.temporaryPassword,
  });

  final String userId;
  final String temporaryPassword;

  @override
  State<DefinePasswordPage> createState() => _DefinePasswordPageState();
}

class _DefinePasswordPageState extends State<DefinePasswordPage> {
  final _form = GlobalKey<FormState>();
  late final _temporary = TextEditingController(text: widget.temporaryPassword);
  final _newPassword = TextEditingController();
  final _confirmation = TextEditingController();

  bool _asksTemporary = false;
  bool _submitting = false;
  bool _done = false;
  String? _failure;

  @override
  void dispose() {
    _temporary.dispose();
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
      await AppScope.of(context).auth.service.setPermanentPassword(
            userId: widget.userId,
            temporaryPassword: _temporary.text,
            newPassword: _newPassword.text,
          );
      if (mounted) setState(() => _done = true);
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      if (mounted) Navigator.of(context).pop();
      return;
    } on TemporaryPasswordMismatchException {
      if (mounted) {
        _temporary.clear();
        setState(() {
          _asksTemporary = true;
          _failure = 'A senha temporária não confere. Digite a senha que chegou '
              'por e-mail ou entre de novo pelo login.';
        });
      }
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
        title: 'Senha definida',
        child: AuthAlert(
          kind: AuthAlertKind.success,
          message: 'Pronto! Faça login com sua nova senha.',
        ),
      );
    }

    final failure = _failure;
    return AuthFormPage(
      title: 'Defina sua senha',
      subtitle: 'Este é seu primeiro acesso. Escolha uma senha definitiva para continuar.',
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
              if (_asksTemporary) ...[
                AuthField(
                  label: 'Senha temporária (a do e-mail)',
                  controller: _temporary,
                  validator: validateTemporaryPassword,
                  obscure: true,
                  autofillHints: const [AutofillHints.password],
                ),
                const SizedBox(height: 20),
              ],
              AuthField(
                label: 'Nova senha',
                controller: _newPassword,
                validator: validateStrongPassword,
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
                label: _submitting ? 'Salvando...' : 'Definir senha',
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
