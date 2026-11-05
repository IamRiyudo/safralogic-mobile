import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_scope.dart';
import 'core/auth/auth_controller.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/app_lock_gate.dart';
import 'features/auth/login_page.dart';
import 'features/home/home_shell.dart';

/// Chave do navegador: ao sair da sessão, fecha as telas abertas sobre a inicial.
final _navigatorKey = GlobalKey<NavigatorState>();

class SafraLogicApp extends StatelessWidget {
  const SafraLogicApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final auth = scope.auth;

    return MaterialApp(
      navigatorKey: _navigatorKey,
      builder: (context, child) => ListenableBuilder(
        listenable: scope.settings,
        builder: (context, _) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              disableAnimations:
                  media.disableAnimations || scope.settings.reducedMotion,
            ),
            child: scope.appLock == null
                ? child!
                : AppLockGate(lock: scope.appLock!, auth: auth, child: child!),
          );
        },
      ),
      title: 'SafraLogic',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: ListenableBuilder(
        listenable: auth,
        builder: (context, _) {
          if (auth.status == AuthStatus.loggedOut) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _navigatorKey.currentState?.popUntil((route) => route.isFirst);
            });
          }
          return switch (auth.status) {
            // A sessão se lê num instante: segue a cor da abertura nativa, sem piscar.
            AuthStatus.checking => const ColoredBox(color: AppColors.fundoAbertura),
            AuthStatus.loggedOut => const LoginPage(),
            AuthStatus.loggedIn => const HomeShell(),
          };
        },
      ),
    );
  }
}
