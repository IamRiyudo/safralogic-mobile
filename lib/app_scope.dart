import 'package:flutter/widgets.dart';

import 'core/api/api_client.dart';
import 'core/auth/auth_controller.dart';
import 'core/db/account_database.dart';
import 'core/security/app_lock.dart';
import 'core/storage/account_wiper.dart';
import 'core/storage/json_store.dart';
import 'core/sync/engine/local_data.dart';
import 'core/sync/engine/sync_coordinator.dart';
import 'core/sync/pending_sends.dart';
import 'features/agenda/agenda_controller.dart';
import 'features/alerts/alerts_controller.dart';
import 'features/settings/app_settings.dart';

/// Dá às telas acesso ao login e à API sem passar por parâmetro.
class AppScope extends InheritedWidget {
  /// [pending] é a fila de envios do banco vista pelas telas; quem não a exercita
  /// (a maioria dos testes) pode omitir.
  AppScope({
    super.key,
    required this.auth,
    required this.api,
    required this.agenda,
    required this.settings,
    PendingSends? pending,
    this._local,
    this.coordinator,
    this.database,
    this.folder,
    this._wiper,
    this.appLock,
    this.alerts,
    required super.child,
  }) : pending = pending ?? PendingSends.none();

  final AuthController auth;
  final ApiClient api;
  final AgendaController agenda;
  final PendingSends pending;
  final AppSettings settings;

  /// Motor de sincronização; teste que não o exercita omite.
  final SyncCoordinator? coordinator;

  /// Banco da conta aberta; só o "Sair apagando" precisa dele.
  final AccountDatabase? database;

  /// Pasta da conta aberta: fotos que esperam envio e rascunhos de formulário.
  final AccountFolder? folder;

  /// Trava do app (biometria ou senha do aparelho); teste que não a exercita omite.
  final AppLock? appLock;

  /// O número do sino de alertas; teste que não o exercita omite.
  final AlertsController? alerts;

  final LocalData? _local;
  final AccountWiper? _wiper;

  /// Apaga os dados da conta no aparelho (Sair e limpeza remota).
  AccountWiper get wiper =>
      _wiper ??
      AccountWiper(
        pending: pending,
        agenda: agenda,
        coordinator: coordinator,
        database: database,
        folder: folder,
      );

  /// Dados do aparelho: toda leitura e escrita dos repositórios passa por aqui.
  LocalData get local => _local!;

  /// Arquivos JSON da conta aberta (rascunhos); nada, em teste sem pasta.
  JsonStore? get accountStore => folder == null ? null : JsonStore.ofAccount(folder!);

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope não encontrado acima deste widget.');
    return scope!;
  }

  /// Sem escopo (teste de uma peça solta) não é erro: devolve nada.
  static AppScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>();

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      auth != oldWidget.auth || api != oldWidget.api || agenda != oldWidget.agenda ||
      pending != oldWidget.pending || settings != oldWidget.settings;
}
