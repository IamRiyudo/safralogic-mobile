import 'package:flutter/material.dart';

import '../../core/data/paged_list.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/surface.dart';
import '../common/error_text.dart';
import '../common/paged_footer.dart';

/// Caixa de uma lista paginada com os quatro estados: carregando (esqueleto),
/// erro com nova tentativa (nunca vira lista vazia), vazia com a próxima ação
/// e a lista com "Mostrando 1–20 de N". Escuta a [list] sozinha.
class PagedSurface<T> extends StatelessWidget {
  const PagedSurface({
    super.key,
    required this.list,
    required this.itemBuilder,
    required this.empty,
    required this.noun,
    this.header,
  });

  final PagedList<T> list;
  final Widget Function(BuildContext context, T item) itemBuilder;

  /// Mostrado quando o servidor respondeu e não há nada.
  final Widget empty;

  /// Plural para as mensagens de erro, por exemplo "produtores".
  final String noun;

  /// Faixa acima da lista (busca, botão "Novo"), dentro da mesma caixa.
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: list,
      builder: (context, _) {
        final items = list.items;
        final Widget body;
        if (list.isFirstLoad) {
          body = const Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              children: [
                Skeleton(height: 64),
                SizedBox(height: 12),
                Skeleton(height: 64),
                SizedBox(height: 12),
                Skeleton(height: 64),
              ],
            ),
          );
        } else if (items.isEmpty && list.error != null) {
          body = Padding(
            padding: const EdgeInsets.all(16),
            child: AppAlert(
              message: errorText(list.error!, 'Não deu para carregar os $noun.'),
              actionLabel: 'Tentar de novo',
              onAction: list.refresh,
            ),
          );
        } else if (items.isEmpty) {
          body = empty;
        } else {
          body = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RowList(children: [for (final item in items) itemBuilder(context, item)]),
              const Divider(),
              PagedFooter<T>(list: list, noun: noun),
            ],
          );
        }
        return Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (header != null) ...[header!, const Divider()],
              body,
            ],
          ),
        );
      },
    );
  }
}
