import 'package:flutter/widgets.dart';

import '../../app_scope.dart';
import 'app_toast.dart';

/// Avisa uma vez, em um toast, o que a fila de envios mandou sozinha ao
/// servidor (registros feitos sem sinal que subiram quando a conexão voltou).
/// Envio que a tela esperou e já contou não aparece aqui (`SentNotices`).
class SentToastListener extends StatefulWidget {
  const SentToastListener({super.key, required this.child});

  final Widget child;

  @override
  State<SentToastListener> createState() => _SentToastListenerState();
}

class _SentToastListenerState extends State<SentToastListener> {
  Listenable? _listenable;
  AppScope? _scope;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = AppScope.of(context);
    if (identical(scope.visits, _scope?.visits) && identical(scope.syncQueue, _scope?.syncQueue)) return;
    _listenable?.removeListener(_announce);
    _scope = scope;
    _listenable = Listenable.merge([scope.visits.notices, scope.syncQueue.notices])..addListener(_announce);
  }

  @override
  void dispose() {
    _listenable?.removeListener(_announce);
    super.dispose();
  }

  void _announce() {
    final scope = _scope;
    if (scope == null || !mounted) return;
    final titles = [...scope.visits.notices.take(), ...scope.syncQueue.notices.take()];
    if (titles.isEmpty) return;
    if (titles.length == 1) {
      showToast(context, 'Enviado ao servidor', description: titles.first);
    } else {
      showToast(context, '${titles.length} registros enviados ao servidor', description: titles.join(', '));
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
