import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/list_rows.dart';
import '../../core/widgets/status_badge.dart';
import '../field/field_situation.dart';
import 'farm_models.dart';

/// Linha de fazenda: nome, cidade e UF, e a contagem de talhões e a situação
/// do mapa em selos escritos.
class FarmRow extends StatelessWidget {
  const FarmRow({super.key, required this.farm, required this.onTap});

  final FarmDetails farm;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListRow(
      title: farm.name,
      subtitle: farm.place,
      onTap: onTap,
      meta: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          StatusBadge(plural(farm.fieldCount, 'talhão', 'talhões')),
          StatusBadge(
            farm.hasLocation ? 'Localizada no mapa' : 'Sem localização',
            tone: farm.hasLocation ? BadgeTone.success : BadgeTone.neutral,
            icon: farm.hasLocation ? LucideIcons.mapPin : LucideIcons.mapPinOff,
          ),
        ],
      ),
    );
  }
}
