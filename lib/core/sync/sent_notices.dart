import 'package:flutter/foundation.dart';

/// O que a fila enviou sozinha (sem a pessoa esperar), para o app avisar uma
/// vez em um toast. Envio que a própria tela esperou e já contou não entra:
/// [silence] marca o pedido antes de enviar e [announce] devolve o aviso se a
/// tela desistiu de esperar.
class SentNotices extends ChangeNotifier {
  final List<String> _titles = [];
  final Set<String> _silent = {};

  void silence(String localId) => _silent.add(localId);

  void announce(String localId) => _silent.remove(localId);

  void record(String localId, String title) {
    if (_silent.remove(localId)) return;
    _titles.add(title);
  }

  /// Chamar uma vez ao fim de cada rodada de envio.
  void flush() {
    if (_titles.isNotEmpty) notifyListeners();
  }

  List<String> take() {
    final taken = List<String>.of(_titles);
    _titles.clear();
    return taken;
  }
}
