import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/security/app_lock.dart';
import '../../core/theme/app_colors.dart';
import 'auth_backdrop.dart';
import 'auth_parts.dart';
import 'brand_mark.dart';

/// Cobre o app inteiro (inclusive as telas abertas por cima) com a tela de trava
/// enquanto houver sessão e o [AppLock] estiver trancado. Fica acima do
/// `Navigator`, por isso nenhuma rota fica visível por baixo.
///
/// Também repassa ao [AppLock] quando o app vai e volta do segundo plano. Só
/// `paused` conta: `inactive` é a janela da biometria, uma chamada, o seletor.
class AppLockGate extends StatefulWidget {
  const AppLockGate({
    super.key,
    required this.lock,
    required this.auth,
    required this.child,
  });

  final AppLock lock;
  final AuthController auth;
  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
        widget.lock.didEnterBackground();
      case AppLifecycleState.resumed:
        // Trancar mostra a tela de trava, que pede a identificação ao aparecer.
        if (widget.auth.status == AuthStatus.loggedIn) widget.lock.didReturn();
      default:
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.lock, widget.auth]),
      builder: (context, _) {
        final covered = widget.auth.status == AuthStatus.loggedIn && widget.lock.locked;
        return Stack(
          fit: StackFit.expand,
          children: [
            // Sem foco nem leitor de tela por baixo: o que está coberto não se alcança.
            ExcludeFocus(
              excluding: covered,
              child: ExcludeSemantics(excluding: covered, child: widget.child),
            ),
            if (covered) LockScreen(lock: widget.lock, auth: widget.auth),
          ],
        );
      },
    );
  }
}

/// Tela de trava, no padrão visual do login.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.lock, required this.auth});

  final AppLock lock;
  final AuthController auth;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  @override
  void initState() {
    super.initState();
    // Pede a identificação ao abrir, sem esperar o toque.
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.lock.unlock());
  }

  @override
  Widget build(BuildContext context) {
    final lock = widget.lock;
    return Scaffold(
      backgroundColor: AppColors.fundoAbertura,
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const AuthBackdrop(),
          AuthScroll(
            padding: authPagePadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BrandMark(),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: AuthCard(
                        title: 'App bloqueado',
                        subtitle: 'Confirme com a biometria ou a senha do aparelho para continuar.',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (lock.lastAttemptFailed) ...[
                              const AuthAlert(
                                message: 'Não foi possível confirmar. Tente de novo.',
                              ),
                              const SizedBox(height: 20),
                            ],
                            AuthSubmitButton(
                              label: lock.authenticating ? 'Aguardando...' : 'Desbloquear',
                              loading: lock.authenticating,
                              icon: LucideIcons.lockOpen,
                              onPressed: lock.unlock,
                            ),
                            if (lock.lastAttemptFailed) ...[
                              const SizedBox(height: 8),
                              OutlinedButton(
                                onPressed: widget.auth.leaveLockedSession,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  backgroundColor: Colors.transparent,
                                  side: BorderSide(color: Colors.white.withValues(alpha: 0.5)),
                                ),
                                child: const Text('Entrar com a senha da conta'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                AuthFooter(color: Colors.white.withValues(alpha: 0.6)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
