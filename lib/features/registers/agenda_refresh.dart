import 'package:flutter/widgets.dart';

import '../../app_scope.dart';

/// Atualiza o que o app guarda para uso sem sinal (fazendas e talhões da
/// agenda) depois de criar, editar ou excluir um cadastro. Sem `AppScope`
/// acima (telas de teste isoladas) não faz nada.
Future<void> refreshAgenda(BuildContext context) async {
  final scope = context.getInheritedWidgetOfExactType<AppScope>();
  await scope?.agenda.refresh();
}
