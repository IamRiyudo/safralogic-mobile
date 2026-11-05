import 'package:flutter/foundation.dart';

import 'json_store.dart';

/// Quem guarda dados de uma conta em memória e precisa soltá-los quando ela sai.
abstract interface class AccountBound {
  /// Para o trabalho em andamento e esquece o que está em memória, sem apagar
  /// os arquivos: quem voltar a entrar encontra as próprias pendências.
  void closeAccount();
}

/// Mantém a pasta aberta igual à conta que está dentro do app.
class AccountSession {
  AccountSession({
    required Listenable changes,
    required this._accountId,
    required this._folder,
    required this._bound,
  }) {
    changes.addListener(_sync);
  }

  final String? Function() _accountId;
  final AccountFolder _folder;
  final List<AccountBound> _bound;

  String? _current;

  void _sync() {
    final id = _accountId();
    if (id == _current) return;
    if (_current != null) {
      for (final item in _bound) {
        item.closeAccount();
      }
      _folder.close();
    }
    _current = id;
    if (id != null) _folder.open(id);
  }
}
