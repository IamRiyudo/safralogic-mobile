import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/page_header.dart';
import '../agenda/agenda_widgets.dart';
import 'field_page.dart';

/// Todos os talhões do agrônomo, agrupados por fazenda.
class FieldsPage extends StatelessWidget {
  const FieldsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final agenda = scope.agenda;

    return Scaffold(
      appBar: AppBar(title: const BrandTitle()),
      body: ListenableBuilder(
        listenable: Listenable.merge([agenda, scope.visits]),
        builder: (context, _) {
          final snap = agenda.snapshot;
          final farms = [...?snap?.farms]..sort((a, b) => a.name.compareTo(b.name));

          return RefreshIndicator(
            onRefresh: agenda.refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                const PageHeader(title: 'Talhões', subtitle: 'Todos os talhões, separados por fazenda.'),
                const SizedBox(height: 16),
                SyncBanner(agenda: agenda),
                if (snap != null && snap.fields.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: EmptyHint('Nenhum talhão cadastrado. Cadastre pelo sistema web.'),
                  ),
                for (final farm in farms) ...[
                  SectionTitle(farm.name),
                  if (farm.place.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(farm.place, style: const TextStyle(color: AppColors.textoSecundario)),
                    ),
                  for (final field in snap!.fields.where((f) => f.farmId == farm.id)) ...[
                    Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        leading: const CircleAvatar(
                          backgroundColor: AppColors.marcaClara,
                          foregroundColor: AppColors.marcaEscura,
                          child: Icon(Icons.map_outlined),
                        ),
                        title: Text(field.identification, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text([
                          field.currentCrop ?? 'Sem cultura',
                          if (field.area != null) '${formatNumber(field.area)} ha',
                          if (scope.visits.of(field.id).isNotEmpty)
                            '${scope.visits.of(field.id).length} visita(s) aguardando envio',
                        ].join(' · ')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => FieldPage(fieldId: field.id),
                        )),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
