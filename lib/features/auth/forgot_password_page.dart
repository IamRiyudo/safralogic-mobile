import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/auth/auth_service.dart';
import '../../core/theme/app_colors.dart';
import 'auth_parts.dart';
import 'auth_validators.dart';
import 'reset_password_page.dart';

/// Pede o código de recuperação por e-mail.
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();

  bool _submitting = false;
  bool _sent = false;
  String? _failure;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_form.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _failure = null;
    });
    try {
      await AppScope.of(context)
          .auth
          .service
          .requestPasswordReset(_email.text.trim());
      if (mounted) setState(() => _sent = true);
    } on OfflineException {
      _finish(authOfflineMessage);
    } on TooManyAttemptsException {
      _finish(authTooManyAttemptsMessage);
    } on AuthRequestException catch (e) {
      _finish(_requestMessage(e));
    } on Exception {
      _finish(authGenericMessage);
    }
    if (mounted) setState(() => _submitting = false);
  }

  String _requestMessage(AuthRequestException e) => switch (e.statusCode) {
        404 => 'Não há conta com esse e-mail. Confira se digitou o mesmo do cadastro.',
        400 => 'Confira o e-mail digitado.',
        _ => e.serverMessage ?? authGenericMessage,
      };

  void _finish(String failure) {
    if (mounted) setState(() => _failure = failure);
  }

  void _backToLogin() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    return _sent ? _sentCard() : _formCard();
  }

  Widget _sentCard() {
    return AuthFormPage(
      title: 'Verifique seu e-mail',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AuthAlert(
            kind: AuthAlertKind.success,
            icon: LucideIcons.mailCheck,
            message:
                'Se o e-mail estiver cadastrado, você receberá um código de recuperação.',
          ),
          const SizedBox(height: 24),
          AuthSubmitButton(
            label: 'Já tenho o código',
            icon: LucideIcons.arrowRight,
            onPressed: () => Navigator.of(context).pushReplacement<void, void>(
              authRoute(ResetPasswordPage(email: _email.text.trim())),
            ),
          ),
          const SizedBox(height: 12),
          _backLink(),
        ],
      ),
    );
  }

  Widget _formCard() {
    final failure = _failure;
    return AuthFormPage(
      title: 'Recuperar senha',
      subtitle: 'Informe seu e-mail cadastrado para receber um código de recuperação.',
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
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 20),
            AuthSubmitButton(
              label: _submitting ? 'Enviando...' : 'Enviar código',
              loading: _submitting,
              onPressed: _submit,
            ),
            const SizedBox(height: 12),
            _backLink(),
          ],
        ),
      ),
    );
  }

  Widget _backLink() {
    return AuthLink(
      label: 'Voltar para o login',
      color: AppColors.textoSecundario,
      weight: FontWeight.w500,
      onPressed: _backToLogin,
    );
  }
}
