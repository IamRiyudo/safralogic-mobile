import 'package:flutter/material.dart';

import '../../core/data/paged_list.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import 'error_text.dart';

/// Rodapé de lista paginada: "Mostrando 1–20 de N", o botão "Carregar mais"
/// (rolagem infinita não, pois o portal e o mercado paginam) e o erro da página
/// seguinte com "Tentar de novo", sem descartar o que já foi carregado.
class PagedFooter<T> extends StatelessWidget {
  const PagedFooter({super.key, required this.list, required this.noun});

  final PagedList<T> list;

  /// Plural usado no aviso de erro, por exemplo "relatórios".
  final String noun;

  @override
  Widget build(BuildContext context) {
    final shown = list.items.length;
    final error = list.error;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Mostrando ${shown == 0 ? 0 : 1}–$shown de ${list.total}',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: AppColors.textoSecundario),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            AppAlert(
              message: errorText(error, 'Não deu para carregar mais $noun.'),
              actionLabel: 'Tentar de novo',
              onAction: list.loadMore,
            ),
          ] else if (list.hasMore) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: list.loading ? null : list.loadMore,
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: Text(list.loading ? 'Carregando…' : 'Carregar mais'),
            ),
          ],
        ],
      ),
    );
  }
}
