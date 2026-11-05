import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/status_badge.dart';
import '../../core/widgets/surface.dart';
import '../agenda/detail_widgets.dart';
import '../agenda/models.dart';
import '../field/field_page.dart';

/// Visita em somente leitura (`VisitaFormDialog` do web com `somenteLeitura`):
/// as partes respondem "qual visita", "o que foi visto", "próximas etapas" e
/// "fotos", cada uma numa [Surface] com título; nada solto no fundo.
class VisitDetailPage extends StatelessWidget {
  const VisitDetailPage({
    super.key,
    required this.visit,
    this.showFieldButton = true,
  });

  final Visit visit;
  final bool showFieldButton;

  @override
  Widget build(BuildContext context) {
    final agenda = AppScope.of(context).agenda;
    final field = agenda.field(visit.fieldId);
    final farm = field == null ? null : agenda.farm(field.farmId);
    final v = visit;
    final texts = Theme.of(context).textTheme;

    final seen = hasText(v.diagnostico) || hasText(v.atividades);

    return Scaffold(
      appBar: AppBar(title: const Text('Visita técnica')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Surface(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    v.title,
                    style: texts.titleLarge,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 8),
                v.open
                    ? const StatusBadge(
                        'Em aberto',
                        tone: BadgeTone.warning,
                        icon: LucideIcons.clock,
                      )
                    : const StatusBadge(
                        'Finalizada',
                        tone: BadgeTone.success,
                        icon: LucideIcons.circleCheck,
                      ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          DetailGroup(
            title: 'Qual visita',
            padded: false,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
                child: Column(
                  children: [
                    DetailLine(label: 'Data', value: formatDate(v.date)),
                    ...detailLines([
                      ('Fazenda', farm?.name),
                      ('Talhão', field?.identification),
                    ]),
                    if (field == null)
                      const DetailLine(
                        label: 'Talhão',
                        value: 'Não encontrado neste aparelho',
                      ),
                  ],
                ),
              ),
              if (showFieldButton && field != null) ...[
                const Divider(),
                ListRow(
                  title: 'Abrir ficha do talhão',
                  leading: const Icon(
                    LucideIcons.landPlot,
                    size: 16,
                    color: AppColors.textoSecundario,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => FieldPage(fieldId: field.id),
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (seen) ...[
            const SizedBox(height: 16),
            DetailGroup(
              title: 'O que foi visto',
              children: [
                DetailText('Diagnóstico geral', v.diagnostico),
                DetailText('Atividades realizadas', v.atividades),
              ],
            ),
          ],
          if (v.diagnosticItems.isNotEmpty) ...[
            const SizedBox(height: 16),
            DetailGroup(
              title: 'Itens diagnósticos',
              trailing: DetailCount(v.diagnosticItems.length),
              padded: false,
              children: [
                RowList(
                  children: [
                    for (final d in v.diagnosticItems)
                      ListRow(
                        title: d.name,
                        subtitle: libraryTypeLabel(d.type).isEmpty
                            ? null
                            : libraryTypeLabel(d.type),
                        trailing: _Severity(d.nivel),
                      ),
                  ],
                ),
              ],
            ),
          ],
          if (hasText(v.proximasEtapas)) ...[
            const SizedBox(height: 16),
            DetailGroup(
              title: 'Próximas etapas',
              children: [DetailText('O que fica combinado', v.proximasEtapas)],
            ),
          ],
          const SizedBox(height: 16),
          DetailGroup(
            title: 'Fotos',
            trailing: DetailCount(v.photoCount),
            padded: v.photoKeys.isNotEmpty,
            children: [
              if (v.photoKeys.isEmpty)
                const EmptyState(
                  icon: LucideIcons.imageOff,
                  title: 'Nenhuma foto nesta visita',
                )
              else
                GridView.count(
                  crossAxisCount: 3,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (var i = 0; i < v.photoKeys.length; i++)
                      _RemotePhoto(
                        objectKey: v.photoKeys[i],
                        index: i + 1,
                        total: v.photoKeys.length,
                      ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Foto da visita baixada pela API (a rota pede o token, então não dá para
/// usar Image.network direto). Carregando é esqueleto; sem sinal, o quadrado
/// avisa e um toque tenta de novo.
class _RemotePhoto extends StatefulWidget {
  const _RemotePhoto({
    required this.objectKey,
    required this.index,
    required this.total,
  });

  final String objectKey;
  final int index;
  final int total;

  @override
  State<_RemotePhoto> createState() => _RemotePhotoState();
}

class _RemotePhotoState extends State<_RemotePhoto> {
  Future<Uint8List>? _bytes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bytes ??= _load();
  }

  Future<Uint8List> _load() async {
    final response = await AppScope.of(context).api.dio.get<List<int>>(
      '/visits/photos/${widget.objectKey}',
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data!);
  }

  void _retry() {
    // O erro é mostrado pelo FutureBuilder; `ignore` evita o aviso de erro
    // sem tratador no quadro em que o toque acontece.
    final next = _load()..ignore();
    setState(() {
      _bytes = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final label = 'Foto ${widget.index} de ${widget.total}';
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadii.field),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.field),
          border: Border.all(color: AppColors.divisoria),
        ),
        child: ColoredBox(
          color: AppColors.apoio,
          child: FutureBuilder<Uint8List>(
            future: _bytes,
            builder: (context, snap) {
              final data = snap.data;
              if (data != null) {
                return Semantics(
                  button: true,
                  image: true,
                  label: '$label, toque para ampliar',
                  child: InkWell(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => _PhotoViewer(bytes: data, title: label),
                    ),
                    child: Image.memory(
                      data,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) =>
                          const _PhotoFailure(label: 'Foto inválida'),
                    ),
                  ),
                );
              }
              if (snap.hasError) {
                return Semantics(
                  button: true,
                  label: '$label não carregou, toque para tentar de novo',
                  child: InkWell(
                    onTap: _retry,
                    child: const _PhotoFailure(label: 'Tentar de novo'),
                  ),
                );
              }
              return const Skeleton(height: double.infinity, radius: 0);
            },
          ),
        ),
      ),
    );
  }
}

class _PhotoFailure extends StatelessWidget {
  const _PhotoFailure({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            LucideIcons.cloudOff,
            size: 20,
            color: AppColors.textoSecundario,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: AppColors.textoSecundario),
          ),
        ],
      ),
    );
  }
}

/// Foto ampliada (`LightboxFotoDialog` do web): título, foto contida e fechar.
class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.bytes, required this.title});

  final Uint8List bytes;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.modal),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 8, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Fechar',
                  icon: const Icon(LucideIcons.x),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadii.field),
                  child: ColoredBox(
                    color: AppColors.apoio,
                    child: InteractiveViewer(
                      child: Image.memory(bytes, fit: BoxFit.contain),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Severidade do item (`Badge` do web): leve é verde, moderado âmbar e severo
/// vermelho, sempre com o nível escrito.
class _Severity extends StatelessWidget {
  const _Severity(this.nivel);

  final String nivel;

  @override
  Widget build(BuildContext context) {
    final tone = switch (nivel) {
      'SEVERO' => BadgeTone.danger,
      'MODERADO' => BadgeTone.warning,
      _ => BadgeTone.success,
    };
    return StatusBadge(severityLabel(nivel), tone: tone);
  }
}
