import 'package:flutter/widgets.dart';

import 'core/api/api_client.dart';
import 'core/auth/auth_controller.dart';
import 'features/agenda/agenda_controller.dart';
import 'features/settings/app_settings.dart';
import 'features/visit/visit_queue.dart';

/// Dá às telas acesso ao login e à API sem passar por parâmetro.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.auth,
    required this.api,
    required this.agenda,
    required this.visits,
    required this.settings,
    required super.child,
  });

  final AuthController auth;
  final ApiClient api;
  final AgendaController agenda;
  final VisitQueue visits;
  final AppSettings settings;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope não encontrado acima deste widget.');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      auth != oldWidget.auth || api != oldWidget.api || agenda != oldWidget.agenda ||
      visits != oldWidget.visits || settings != oldWidget.settings;
}
