import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/api/api_client.dart';
import '../../core/storage/account_session.dart';
import 'alerts_repository.dart';

/// O número do sino. Confere de minuto em minuto (o servidor gera o atraso e o
/// laudo vencido na hora em que a contagem é lida) e quando o app volta ao
/// primeiro plano. Sem sinal, mantém o último número e diz que está sem conexão.
class AlertsController extends ChangeNotifier implements AccountBound {
  AlertsController(this.repository);

  final AlertsRepository repository;

  static const interval = Duration(minutes: 1);

  int _unread = 0;
  bool _offline = false;
  Timer? _timer;

  int get unread => _unread;
  bool get offline => _offline;

  /// Começa a conferir; chamar de novo não duplica o relógio.
  void start() {
    if (_timer != null) return;
    _timer = Timer.periodic(interval, (_) => refreshCount());
    refreshCount();
  }

  Future<void> refreshCount() async {
    try {
      _unread = await repository.unreadCount();
      _offline = false;
    } on Object catch (e) {
      if (isNetworkError(e)) _offline = true;
    }
    notifyListeners();
  }

  /// O número cai na hora; se o servidor recusar, volta ao que ele diz e o erro sobe.
  Future<void> markRead(int id) async {
    if (_unread > 0) {
      _unread--;
      notifyListeners();
    }
    try {
      await repository.markRead(id);
    } on Object {
      await refreshCount();
      rethrow;
    }
  }

  Future<int> markAllRead() async {
    final updated = await repository.markAllRead();
    _unread = 0;
    notifyListeners();
    return updated;
  }

  @override
  void closeAccount() {
    _timer?.cancel();
    _timer = null;
    _unread = 0;
    _offline = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
