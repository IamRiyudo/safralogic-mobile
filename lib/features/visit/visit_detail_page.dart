import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../agenda/detail_widgets.dart';
import '../agenda/models.dart';
import '../field/field_page.dart';

class VisitDetailPage extends StatelessWidget {
  const VisitDetailPage({super.key, required this.visit, this.showFieldButton = true});

  final Visit visit;
  final bool showFieldButton;

  @override
  Widget build(BuildContext context) {
    final agenda = AppScope.of(context).agenda;
    final field = agenda.field(visit.fieldId);
    final farm = field == null ? null : agenda.farm(field.farmId);
    final v = visit;

    return Scaffold(
      appBar: AppBar(title: const Text('Visita técnica')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(v.title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 16),
          DetailCard(children: [
            DetailRow('Data', formatDate(v.date)),
            DetailRow('Situação', v.open ? 'Em aberto' : 'Finalizada'),
            DetailRow('Talhão', field?.identification),
            DetailRow('Fazenda', farm?.name),
            DetailBlock('Diagnóstico geral', v.diagnostico),
            if (v.diagnosticItems.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Itens diagnósticos',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              for (final d in v.diagnosticItems)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          libraryTypeLabel(d.type).isEmpty ? d.name : '${d.name} (${libraryTypeLabel(d.type)})',
                        ),
                      ),
                      _Severidade(d.nivel),
                    ],
                  ),
                ),
            ],
            DetailBlock('Atividades realizadas', v.atividades),
            DetailBlock('Próximas etapas', v.proximasEtapas),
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
          const SizedBox(height: 16),
          Text('Fotos (${v.photoCount})',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          if (v.photoKeys.isEmpty)
            const Text('Nenhuma foto nesta visita.', style: TextStyle(color: AppColors.textoSecundario))
          else
            GridView.count(
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [for (final key in v.photoKeys) _RemotePhoto(objectKey: key)],
            ),
        ],
      ),
    );
  }
}

/// Foto da visita baixada pela API (a rota pede o token, então não dá para
/// usar Image.network direto). Sem sinal, mostra um aviso no lugar.
class _RemotePhoto extends StatefulWidget {
  const _RemotePhoto({required this.objectKey});

  final String objectKey;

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

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: ColoredBox(
        color: AppColors.apoio,
        child: FutureBuilder<Uint8List>(
          future: _bytes,
          builder: (context, snap) {
            if (snap.hasData) {
              return GestureDetector(
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => Dialog(child: InteractiveViewer(child: Image.memory(snap.data!))),
                ),
                child: Image.memory(snap.data!, fit: BoxFit.cover),
              );
            }
            if (snap.hasError) {
              return const Center(
                child: Icon(Icons.cloud_off_outlined, color: AppColors.textoSecundario),
              );
            }
            return const Center(child: CircularProgressIndicator(strokeWidth: 2));
          },
        ),
      ),
    );
  }
}

class _Severidade extends StatelessWidget {
  const _Severidade(this.nivel);

  final String nivel;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (nivel) {
      'SEVERO' => (AppColors.erro, AppColors.erroClaro),
      'MODERADO' => (AppColors.alerta, AppColors.alertaClaro),
      _ => (AppColors.sucesso, AppColors.marcaClara),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Text(severityLabel(nivel), style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}
