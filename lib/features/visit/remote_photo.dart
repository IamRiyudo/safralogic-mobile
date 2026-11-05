import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../../core/widgets/surface.dart';

/// Foto da visita baixada pela API (a rota pede o token, então não dá para
/// usar Image.network direto). Carregando é esqueleto; sem sinal, o quadrado
/// avisa e um toque tenta de novo.
class RemotePhoto extends StatefulWidget {
  const RemotePhoto({
    super.key,
    required this.objectKey,
    required this.index,
    required this.total,
  });

  final String objectKey;
  final int index;
  final int total;

  @override
  State<RemotePhoto> createState() => _RemotePhotoState();
}

class _RemotePhotoState extends State<RemotePhoto> {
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
