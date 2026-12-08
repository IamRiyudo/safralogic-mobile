import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/auth/auth_service.dart';
import '../../core/theme/app_colors.dart';
import 'auth_backdrop.dart';
import 'auth_parts.dart';
import 'auth_validators.dart';
import 'brand_mark.dart';
import 'define_password_page.dart';
import 'forgot_password_page.dart';

/// Primeira tela do app sem sessão. Medidas do login do web a 390 x 844.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();

  bool _submitting = false;
  String? _failure;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_form.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _failure = null;
    });

    final password = _password.text;
    try {
      await AppScope.of(context).auth.login(
            username: _username.text.trim(),
            password: password,
          );
      TextInput.finishAutofillContext();
    } on PasswordChangeRequiredException catch (e) {
      _finish();
      if (!mounted) return;
      _password.clear();
      await Navigator.of(context).push<void>(
        authRoute(DefinePasswordPage(
          userId: e.userId,
          temporaryPassword: password,
        )),
      );
    } on InvalidCredentialsException {
      _finish('Usuário ou senha incorretos.');
    } on OfflineException {
      _finish(authOfflineMessage);
    } on TooManyAttemptsException {
      _finish(authTooManyAttemptsMessage);
    } on AuthRequestException catch (e) {
      _finish(e.serverMessage ?? authGenericMessage);
    } on Exception {
      _finish(authGenericMessage);
    }
  }

  void _finish([String? failure]) {
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _failure = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = AppScope.of(context).auth;
    final message = _failure ?? auth.error;
    final notice = _failure == null ? auth.notice : null;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: authOverlayStyle(AppColors.fundoAbertura),
      child: Scaffold(
        backgroundColor: AppColors.fundoAbertura,
        resizeToAvoidBottomInset: false,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const AuthBackdrop(),
            AuthScroll(
              padding: authPagePadding(context),
              // Logo, conteúdo e rodapé na mesma coluna de até 1152 px, como o
              // `max-w-6xl mx-auto` do web: as bordas esquerdas batem.
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1152),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const BrandMark(),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: _LoginLayout(card: _loginCard(message, notice)),
                        ),
                      ),
                      AuthFooter(color: Colors.white.withValues(alpha: 0.6)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _loginCard(String? message, String? notice) {
    return AuthCard(
      title: 'Entrar no SafraLogic',
      subtitle: 'Use o usuário e a senha que você recebeu.',
      child: AutofillGroup(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (message != null) ...[
                AuthAlert(message: message),
                const SizedBox(height: 20),
              ] else if (notice != null) ...[
                AuthAlert(message: notice, kind: AuthAlertKind.success),
                const SizedBox(height: 20),
              ],
              const SizedBox(height: 4),
              AuthField(
                label: 'Usuário',
                controller: _username,
                validator: requireUsername,
                icon: LucideIcons.user,
                autofillHints: const [AutofillHints.username],
              ),
              const SizedBox(height: 24),
              AuthField(
                label: 'Senha',
                controller: _password,
                validator: requirePassword,
                icon: LucideIcons.lock,
                obscure: true,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: AuthLink(
                  label: 'Esqueci minha senha',
                  onPressed: _submitting
                      ? null
                      : () => Navigator.of(context).push<void>(
                            authRoute(const ForgotPasswordPage()),
                          ),
                ),
              ),
              const SizedBox(height: 20),
              AuthSubmitButton(
                label: _submitting ? 'Entrando...' : 'Entrar',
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

/// Distribuição do login pela largura, igual ao `LoginPage.tsx` do web:
/// até 1023 px o cartão sozinho, centralizado (máx. 448 px, no AuthCard);
/// de 1024 px em diante (tablet deitado) duas colunas, com a frase do
/// produto à esquerda e o cartão à direita (`lg:grid-cols-2`, `gap-12`).
class _LoginLayout extends StatelessWidget {
  const _LoginLayout({required this.card});

  final Widget card;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width < 1024) return Center(child: card);
    return Row(
      children: [
        const Expanded(child: _Manifesto()),
        const SizedBox(width: 48),
        Expanded(child: card),
      ],
    );
  }
}

/// A frase do web, com os mesmos textos; some abaixo de 1024 px como lá.
class _Manifesto extends StatelessWidget {
  const _Manifesto();

  static const _items = [
    ('Talhões', 'monitorados'),
    ('Visitas', 'com foto e laudo'),
    ('Relatórios', 'em PDF'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Do talhão ao relatório,\na safra inteira sob controle.',
          style: TextStyle(
            color: Colors.white,
            fontSize: 44,
            fontWeight: FontWeight.w700,
            height: 1.1,
            letterSpacing: -1.1,
          ),
        ),
        const SizedBox(height: 24),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 448),
          child: const Text(
            'Visitas, operações, laudos e ciclos no mesmo lugar, com o '
            'assistente agronômico a um clique.',
            style: TextStyle(
              color: AppColors.molduraTextoSecundario,
              fontSize: 18,
              height: 1.6,
            ),
          ),
        ),
        const SizedBox(height: 40),
        Wrap(
          spacing: 40,
          runSpacing: 16,
          children: [
            for (final (title, detail) in _items)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      height: 24 / 16,
                    ),
                  ),
                  Text(
                    detail,
                    style: const TextStyle(
                      color: AppColors.molduraTextoSecundario,
                      fontSize: 14,
                      height: 20 / 14,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
