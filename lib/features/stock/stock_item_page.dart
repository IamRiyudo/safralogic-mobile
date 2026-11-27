import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/api/api_client.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/surface.dart';
import '../agenda/models.dart' show Farm;
import '../common/error_text.dart';
import '../common/paged_footer.dart';
import '../field/field_page.dart';
import 'stock_adjustment_page.dart';
import 'stock_controller.dart';
import 'stock_entry_page.dart';
import 'stock_models.dart';
import 'stock_repository.dart';
import 'stock_support.dart';

/// Ficha do insumo (`InsumoDetalhePage` do web): os dados e o saldo numa caixa e
/// o extrato, com as ações de movimentar, em outra. Editar e excluir o insumo
/// ficam no portal.
class StockItemPage extends StatefulWidget {
  const StockItemPage({
    super.key,
    required this.itemId,
    this.repository,
    this.farms,
  });

  final int itemId;
  final StockRepository? repository;
  final List<Farm>? farms;

  @override
  State<StockItemPage> createState() => _StockItemPageState();
}

class _StockItemPageState extends State<StockItemPage> {
  StockItemController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final repo =
        widget.repository ?? StockRepository(AppScope.of(context).api.dio);
    _controller = StockItemController(repo, itemId: widget.itemId)..load();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _open(Widget page, String doneMessage) async {
    final item = _controller!.item!;
    final toast = AppToast.of(context);
    final done = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => page));
    if (done == true) toast.show(doneMessage, description: item.name);
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller!;
    return Scaffold(
      appBar: AppBar(title: const Text('Estoque')),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) => RefreshIndicator(
          onRefresh: controller.load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: _children(context, controller),
          ),
        ),
      ),
    );
  }

  List<Widget> _children(BuildContext context, StockItemController controller) {
    final item = controller.item;
    if (controller.notFound) {
      return const [
        Surface(
          child: EmptyState(
            icon: LucideIcons.searchX,
            title: 'Insumo não encontrado',
            message: 'Ele pode ter sido excluído, ou o endereço está errado.',
          ),
        ),
      ];
    }
    if (item == null) {
      final error = controller.error;
      if (error != null) {
        return [
          AppAlert(
            message: isNetworkError(error)
                ? 'Sem conexão. O estoque vem do servidor: confira o sinal e tente de novo.'
                : errorText(error, 'Não deu para carregar o insumo.'),
            actionLabel: 'Tentar de novo',
            onAction: controller.load,
          ),
        ];
      }
      return const [
        Surface(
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
        ),
      ];
    }
    final farms =
        widget.farms ??
        AppScope.of(context).agenda.snapshot?.farms ??
        const <Farm>[];
    final farm = farms.where((f) => f.id == item.farmId).firstOrNull;
    final unit = item.unit.label;
    return [
      PageHeader(title: item.name),
      const SizedBox(height: 16),
      Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SurfaceTitle('Insumo'),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  DetailLine(
                    label: 'Fazenda',
                    value: farm?.name ?? 'Carregando',
                  ),
                  DetailLine(label: 'Grupo', value: item.group.label),
                  DetailLine(label: 'Unidade', value: unit),
                  DetailLine(label: 'Saldo', value: item.balanceText),
                  DetailLine.child(
                    label: 'Situação',
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: stockBadge(item.status),
                    ),
                  ),
                  DetailLine(
                    label: 'Estoque mínimo',
                    value: item.minimum == null
                        ? 'Não definido'
                        : '${formatQuantity(item.minimum!)} $unit',
                  ),
                  DetailLine(
                    label: 'Preço médio',
                    value: '${formatMoney(item.averageCost)} por $unit',
                  ),
                  DetailLine(
                    label: 'Valor em estoque',
                    value: formatMoney(item.stockValue),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Surface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SurfaceTitle('Extrato'),
            Padding(
              padding: const EdgeInsets.all(16),
              child: LayoutBuilder(
                builder: (context, c) {
                  final adjust = OutlinedButton.icon(
                    onPressed: () => _open(
                      StockAdjustmentPage(item: item, controller: controller),
                      'Estoque ajustado',
                    ),
                    icon: const Icon(LucideIcons.clipboardCheck, size: 18),
                    label: const Text('Ajustar estoque'),
                  );
                  final entry = FilledButton.icon(
                    onPressed: () => _open(
                      StockEntryPage(item: item, controller: controller),
                      'Entrada registrada',
                    ),
                    icon: const Icon(LucideIcons.packagePlus, size: 18),
                    label: const Text('Registrar entrada'),
                  );
                  // Mesma largura nos dois; em tela estreita empilham, ainda iguais.
                  return c.maxWidth < 360
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [adjust, const SizedBox(height: 8), entry],
                        )
                      : Row(
                          children: [
                            Expanded(child: adjust),
                            const SizedBox(width: 8),
                            Expanded(child: entry),
                          ],
                        );
                },
              ),
            ),
            const Divider(height: 1),
            _extract(context, controller, item),
          ],
        ),
      ),
    ];
  }

  Widget _extract(
    BuildContext context,
    StockItemController controller,
    StockItem item,
  ) {
    final list = controller.movements;
    if (list.isFirstLoad) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Skeleton(height: 40),
      );
    }
    if (list.items.isEmpty && list.error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: AppAlert(
          message: isNetworkError(list.error!)
              ? 'Sem conexão. O extrato vem do servidor: confira o sinal e tente de novo.'
              : errorText(list.error!, 'Não deu para carregar o extrato.'),
          actionLabel: 'Tentar de novo',
          onAction: list.refresh,
        ),
      );
    }
    if (list.items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Nenhum lançamento ainda. Registre uma entrada para começar o extrato.',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: AppColors.textoSecundario),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RowList(
          children: [
            for (final m in list.items)
              _MovementTile(movement: m, unit: item.unit),
          ],
        ),
        const Divider(height: 1),
        PagedFooter<StockMovement>(list: list, noun: 'lançamentos'),
      ],
    );
  }
}

/// Um lançamento: o tipo, a data, a origem da saída e a observação à esquerda; a
/// quantidade com sinal e o valor à direita.
class _MovementTile extends StatelessWidget {
  const _MovementTile({required this.movement, required this.unit});

  final StockMovement movement;
  final InputUnit unit;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final small = texts.bodySmall?.copyWith(
      color: AppColors.textoSecundario,
      height: 18 / 13,
    );
    final body = texts.bodyMedium?.copyWith(
      fontWeight: FontWeight.w500,
      height: 20 / 14,
    );
    final origin = movement.originText;
    final fieldId = movement.fieldId;
    final tappable = origin != null && fieldId != null;
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(movement.type.label, style: body),
        Text(formatDate(movement.date), style: small),
        if (origin != null)
          Text(
            origin,
            style: small?.copyWith(color: tappable ? AppColors.marca : null),
          ),
        if (movement.note != null) Text(movement.note!, style: small),
      ],
    );
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: column),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(movement.quantityText(unit), style: body),
              Text(formatMoney(movement.totalCost), style: body),
            ],
          ),
        ],
      ),
    );
    if (!tappable) return row;
    return InkWell(
      onTap: () => Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => FieldPage(fieldId: fieldId)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: row,
      ),
    );
  }
}
