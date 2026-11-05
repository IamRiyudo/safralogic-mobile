import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../field/field_page.dart';
import 'detail_widgets.dart';
import 'models.dart';
import 'operation_style.dart';

class OperationDetailPage extends StatelessWidget {
  const OperationDetailPage({super.key, required this.operation, this.showFieldButton = true});

  final Operation operation;
  final bool showFieldButton;

  @override
  Widget build(BuildContext context) {
    final agenda = AppScope.of(context).agenda;
    final field = agenda.field(operation.fieldId);
    final farm = field == null ? null : agenda.farm(field.farmId);
    final o = operation;

    return Scaffold(
      appBar: AppBar(title: Text(o.type.label)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: o.type.color.withValues(alpha: 0.12),
                foregroundColor: o.type.color,
                child: Icon(o.type.icon),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.type.label,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
                    Text(o.pending ? 'Pendente' : 'Concluída'),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          DetailCard(children: [
            DetailRow('Data', '${relativeDay(o.date)} (${formatDate(o.date)})'),
            DetailRow('Hora', shortTime(o.time)),
            DetailRow('Talhão', field?.identification),
            DetailRow('Fazenda', farm?.name),
            DetailRow('Área', o.area == null ? null : '${formatNumber(o.area)} ha'),
            DetailRow('Produto', o.productDescription),
            DetailRow('Dose', o.dosage),
            DetailRow('Equipamento', o.equipment),
            DetailRow('Operador', o.operator),
          ]),
          if (showFieldButton && field != null) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => FieldPage(fieldId: field.id),
              )),
              icon: const Icon(Icons.map_outlined),
              label: const Text('Abrir ficha do talhão'),
            ),
          ],
        ],
      ),
    );
  }
}
