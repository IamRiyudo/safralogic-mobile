import 'package:flutter/widgets.dart';

import 'core/api/api_client.dart';
import 'core/auth/auth_controller.dart';

/// Dá às telas acesso ao login e à API sem passar por parâmetro.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.auth,
    required this.api,
    required super.child,
  });

  final AuthController auth;
  final ApiClient api;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope não encontrado acima deste widget.');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      auth != oldWidget.auth || api != oldWidget.api;
}
