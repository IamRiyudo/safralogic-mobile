import 'package:flutter/widgets.dart';

import 'package:dio/dio.dart';

import 'core/api/api_client.dart';
import 'core/auth/auth_controller.dart';
import 'core/sync/engine/local_data.dart';
import 'core/sync/engine/sync_coordinator.dart';
import 'core/sync/sync_queue.dart';
import 'features/agenda/agenda_controller.dart';
import 'features/settings/app_settings.dart';
import 'features/visit/visit_queue.dart';

/// Dá às telas acesso ao login e à API sem passar por parâmetro.
class AppScope extends InheritedWidget {
  /// [syncQueue] é a fila de envios sem sinal (criar operação, finalizar
  /// visita). Quem não a exercita (a maioria dos testes) pode omitir.
  AppScope({
    super.key,
    required this.auth,
    required this.api,
    required this.agenda,
    required this.visits,
    required this.settings,
    SyncQueue? syncQueue,
    this._local,
    this.coordinator,
    required super.child,
  }) : syncQueue = syncQueue ?? SyncQueue(dio: Dio());

  final AuthController auth;
  final ApiClient api;
  final AgendaController agenda;
  final VisitQueue visits;
  final SyncQueue syncQueue;
  final AppSettings settings;

  /// Motor de sincronização; teste que não o exercita omite.
  final SyncCoordinator? coordinator;

  final LocalData? _local;

  /// Dados do aparelho: toda leitura e escrita dos repositórios passa por aqui.
  LocalData get local => _local!;

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope não encontrado acima deste widget.');
    return scope!;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      auth != oldWidget.auth || api != oldWidget.api || agenda != oldWidget.agenda ||
      visits != oldWidget.visits || syncQueue != oldWidget.syncQueue || settings != oldWidget.settings;
}
