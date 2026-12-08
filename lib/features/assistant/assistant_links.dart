import 'package:flutter/widgets.dart';

import '../field/field_page.dart';
import '../producers/producer_page.dart';

/// A tela do app para o link do portal que o servidor manda junto do "salvo"
/// (`/talhoes/7?aba=operacoes`, `/produtores/3`). Só os registros que o app
/// abre por id ganham o Abrir; os outros links ficam sem botão.
WidgetBuilder? pageForLink(String? link) {
  final uri = link == null ? null : Uri.tryParse(link);
  if (uri == null || uri.pathSegments.length != 2) return null;
  final id = int.tryParse(uri.pathSegments[1]);
  if (id == null) return null;
  return switch (uri.pathSegments[0]) {
    'talhoes' => (_) => FieldPage(
      fieldId: id,
      portalTab: uri.queryParameters['aba'],
    ),
    'produtores' => (_) => ProducerPage(producerId: id),
    _ => null,
  };
}
