import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/surface.dart';
import '../agenda/models.dart' show Farm;
import '../common/error_text.dart';
import '../common/paged_footer.dart';
import '../operations/option_sheet.dart';
import 'stock_controller.dart';
import 'stock_item_page.dart';
import 'stock_models.dart';
import 'stock_repository.dart';
import 'stock_support.dart';

/// Estoque de insumos (`EstoquePage` do web): lista paginada no servidor, com
/// busca, fazenda e "só abaixo do mínimo". O saldo baixa sozinho quando uma
/// operação com insumo é finalizada. O backend não sincroniza o estoque: a
/// leitura é online e, sem sinal, a tela escreve "Sem conexão".
class StockPage extends StatefulWidget {
  const StockPage({super.key, required this.repository, required this.farms});

  /// A aba Mais monta o repositório com o cliente do app; os testes passam o deles.
  final StockRepository repository;

  /// As fazendas do app, lidas na hora de usar (o aparelho pode terminar de carregar depois).
  final List<Farm> Function() farms;

  @override
  State<StockPage> createState() => _StockPageState();
}

class _StockPageState extends State<StockPage> {
  StockListController? _controller;
  final _search = TextEditingController();

  List<Farm> get _farms => widget.farms();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    _controller = StockListController(widget.repository)..refresh();
  }

  @override
  void dispose() {
    _controller?.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickFarm() async {
    final controller = _controller!;
    final picked = await showOptionSheet<int>(
      context,
      title: 'Fazenda',
      selected: controller.farmId ?? 0,
      options: [
        const SheetOption(value: 0, title: 'Todas as fazendas'),
        for (final f in _farms) SheetOption(value: f.id, title: f.name),
      ],
    );
    if (picked != null) await controller.setFarm(picked == 0 ? null : picked);
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller!;
    return Scaffold(
      appBar: AppBar(title: const BrandTitle()),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => RefreshIndicator(
          onRefresh: controller.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              const PageHeader(title: 'Estoque'),
              const SizedBox(height: 16),
              Surface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _filters(context, controller),
                    const Divider(height: 1),
                    _content(context, controller),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filters(BuildContext context, StockListController controller) {
    final farmName = _farms
        .where((f) => f.id == controller.farmId)
        .firstOrNull
        ?.name;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FieldLabel('Buscar insumo'),
          AppTextField(
            controller: _search,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.search,
            onChanged: controller.setQuery,
          ),
          const SizedBox(height: 16),
          const FieldLabel('Fazenda'),
          FieldBox(
            text: farmName ?? 'Todas as fazendas',
            icon: LucideIcons.chevronDown,
            onTap: _pickFarm,
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: () => controller.setBelowMinimum(!controller.belowMinimum),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: Checkbox(
                      value: controller.belowMinimum,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      onChanged: (v) => controller.setBelowMinimum(v ?? false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Só abaixo do mínimo',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w400),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, StockListController controller) {
    final list = controller.items;
    if (list.isFirstLoad) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Skeleton(height: 18, width: 220),
            SizedBox(height: 8),
            Skeleton(height: 14),
            SizedBox(height: 24),
            Skeleton(height: 18, width: 180),
            SizedBox(height: 8),
            Skeleton(height: 14),
          ],
        ),
      );
    }
    if (list.items.isEmpty && list.error != null) {
      final offline = isNetworkError(list.error!);
      return Padding(
        padding: const EdgeInsets.all(16),
        child: AppAlert(
          message: offline
              ? 'Sem conexão. O estoque vem do servidor: confira o sinal e tente de novo.'
              : errorText(list.error!, 'Não deu para carregar o estoque.'),
          actionLabel: 'Tentar de novo',
          onAction: controller.refresh,
        ),
      );
    }
    if (list.items.isEmpty) {
      return controller.filtering
          ? const EmptyState(
              icon: LucideIcons.packageSearch,
              title: 'Nenhum insumo encontrado',
              message: 'Mude a busca ou tire um filtro para ver mais.',
            )
          : const EmptyState(
              icon: LucideIcons.packageSearch,
              title: 'Nenhum insumo cadastrado',
              message: 'Cadastre sementes, adubos, corretivos e defensivos no portal para o saldo baixar sozinho a cada operação finalizada.',
            );
    }
    final names = farmNamesOf(_farms);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RowList(
          children: [
            for (final item in list.items)
              _StockRow(
                item: item,
                subtitle: stockSubtitle(
                  item,
                  names,
                  withFarm: controller.farmId == null,
                ),
                onTap: () => Navigator.of(context)
                    .push<void>(
                      MaterialPageRoute(
                        builder: (_) => StockItemPage(
                          itemId: item.id,
                          repository: widget.repository,
                          farms: widget.farms,
                        ),
                      ),
                    )
                    .then((_) => controller.refresh()),
              ),
          ],
        ),
        const Divider(height: 1),
        PagedFooter<StockItem>(list: list, noun: 'insumos'),
      ],
    );
  }
}

/// Uma linha da lista, com a tipografia da tabela do web: nome em verde 14/20 medium,
/// grupo e fazenda 13/18 em cinza, saldo 14/20 à direita e o selo da situação.
class _StockRow extends StatelessWidget {
  const _StockRow({
    required this.item,
    required this.subtitle,
    required this.onTap,
  });

  final StockItem item;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: texts.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          color: AppColors.marca,
                          height: 20 / 14,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: texts.bodySmall?.copyWith(
                          color: AppColors.textoSecundario,
                          height: 18 / 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      stockBadge(item.status),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  item.balanceText,
                  textAlign: TextAlign.right,
                  style: texts.bodyMedium?.copyWith(
                    height: 20 / 14,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
