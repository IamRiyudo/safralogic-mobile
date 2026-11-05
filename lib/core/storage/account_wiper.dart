import '../db/account_database.dart';
import '../sync/engine/sync_coordinator.dart';
import '../sync/pending_sends.dart';
import '../../features/agenda/agenda_controller.dart';
import 'json_store.dart';

/// Apaga tudo o que a conta aberta guarda no aparelho: fotos que esperam envio,
/// banco e chave, e a pasta da conta. É o único lugar que sabe a ordem certa,
/// usado pelo "Sair apagando" e pela limpeza remota (aparelho perdido).
class AccountWiper {
  AccountWiper({
    required this.pending,
    required this.agenda,
    this.coordinator,
    this.database,
    this.folder,
  });

  final PendingSends pending;
  final AgendaController agenda;
  final SyncCoordinator? coordinator;
  final AccountDatabase? database;
  final AccountFolder? folder;

  /// Não mexe na sessão: quem chama encerra o login depois, do jeito que o caso pede.
  Future<void> wipe() async {
    await pending.deleteUnsentFiles();
    // Para o motor antes de apagar o banco: uma rodada no meio reabriria um banco vazio.
    coordinator?.closeAccount();
    pending.closeAccount();
    agenda.closeAccount();
    await database?.destroy();
    final current = await folder?.current();
    if (current != null && await current.exists()) {
      await current.delete(recursive: true);
    }
  }
}
