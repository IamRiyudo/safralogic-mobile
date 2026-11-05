import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../agenda/agenda_widgets.dart';
import '../agenda/operation_detail_page.dart';
import '../visit/visit_detail_page.dart';
import '../visit/visit_form_page.dart';

/// Ficha do talhão: dados do talhão, operações e visitas, a partir do que está
/// guardado no aparelho (abre sem sinal).
class FieldPage extends StatelessWidget {
  const FieldPage({super.key, required this.fieldId});

  final int fieldId;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final agenda = scope.agenda;

    return ListenableBuilder(
      listenable: Listenable.merge([agenda, scope.visits]),
      builder: (context, _) {
        final field = agenda.field(fieldId);
        final farm = field == null ? null : agenda.farm(field.farmId);
        final operations = agenda.operationsOf(fieldId);
        final visits = agenda.visitsOf(fieldId);
        final pendentes = scope.visits.of(fieldId);

        return Scaffold(
          appBar: AppBar(title: Text(field?.identification ?? 'Talhão')),
          floatingActionButton: field == null
              ? null
              : FloatingActionButton.extended(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => VisitFormPage(fieldId: fieldId, fieldName: field.identification),
                  )),
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: const Text('Registrar visita'),
                ),
          body: field == null
              ? const Center(child: Text('Talhão não encontrado nos dados salvos.'))
              : RefreshIndicator(
                  onRefresh: agenda.refresh,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (farm != null) ...[
                                Text(farm.name,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w600)),
                                if (farm.place.isNotEmpty)
                                  Text(farm.place,
                                      style: const TextStyle(color: AppColors.textoSecundario)),
                                const Divider(height: 24),
                              ],
                              _Info('Cultura atual', field.currentCrop ?? '-'),
                              _Info('Área', field.area == null ? '-' : '${formatNumber(field.area)} ha'),
                              _Info('Tipo de solo', field.soilType ?? '-'),
                            ],
                          ),
                        ),
                      ),
                      if (pendentes.isNotEmpty) ...[
                        SectionTitle('Aguardando envio', count: pendentes.length),
                        for (final p in pendentes) ...[
                          PendingVisitTile(
                            localId: p.localId,
                            title: p.title,
                            subtitle: '${formatDate(p.date)} · ${p.photos.length} foto(s)',
                            status: p.statusLabel,
                            error: p.lastError,
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                      SectionTitle('Visitas do ciclo atual', count: visits.length),
                      if (visits.isEmpty) const EmptyHint('Nenhuma visita registrada.'),
                      for (final v in visits) ...[
                        VisitTile(
                          visit: v,
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                            builder: (_) => VisitDetailPage(visit: v, showFieldButton: false),
                          )),
                          subtitle: [
                            if (v.diagnostico != null && v.diagnostico!.isNotEmpty) v.diagnostico!,
                            if (v.photoCount > 0) '${v.photoCount} foto(s)',
                          ].join(' · '),
                        ),
                        const SizedBox(height: 8),
                      ],
                      SectionTitle('Operações', count: operations.length),
                      if (operations.isEmpty) const EmptyHint('Nenhuma operação cadastrada.'),
                      for (final o in operations) ...[
                        OperationTile(
                          operation: o,
                          showDay: true,
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                            builder: (_) => OperationDetailPage(operation: o, showFieldButton: false),
                          )),
                          subtitle: [
                            ?o.productDescription,
                            ?o.dosage,
                            if (o.area != null) '${formatNumber(o.area)} ha',
                          ].join(' · '),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
                ),
        );
      },
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: AppColors.textoSecundario))),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
