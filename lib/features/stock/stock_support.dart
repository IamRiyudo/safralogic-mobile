import '../../core/widgets/status_badge.dart';
import '../agenda/models.dart' show Farm;
import 'stock_models.dart';

/// Selo da situação: sempre o texto, a cor só reforça.
StatusBadge stockBadge(StockStatus status) => StatusBadge(
  status.label,
  tone: switch (status) {
    StockStatus.ok => BadgeTone.success,
    StockStatus.belowMinimum => BadgeTone.warning,
    StockStatus.outOfStock => BadgeTone.danger,
  },
);

Map<int, String> farmNamesOf(List<Farm> farms) => {
  for (final f in farms) f.id: f.name,
};

/// "Fertilizantes, Fazenda Boa Vista" (a fazenda só quando a lista não está filtrada por ela).
String stockSubtitle(
  StockItem item,
  Map<int, String> farmNames, {
  required bool withFarm,
}) {
  final farm = withFarm ? farmNames[item.farmId] : null;
  return farm == null ? item.group.label : '${item.group.label}, $farm';
}
