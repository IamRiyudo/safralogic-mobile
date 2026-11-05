import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_scope.dart';
import 'core/auth/auth_controller.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/login_page.dart';
import 'features/auth/splash_page.dart';
import 'features/home/home_shell.dart';

class SafraLogicApp extends StatelessWidget {
  const SafraLogicApp({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AppScope.of(context).auth;

    return MaterialApp(
      title: 'SafraLogic',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: ListenableBuilder(
        listenable: auth,
        builder: (context, _) => switch (auth.status) {
          AuthStatus.checking => const SplashPage(),
          AuthStatus.loggedOut => const LoginPage(),
          AuthStatus.loggedIn => const HomeShell(),
        },
      ),
    );
  }
}
