import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../core/widgets/app_alert.dart';
import '../../core/widgets/surface.dart';
import '../common/error_text.dart';
import 'pdf_share.dart';

/// Monta o visor de um PDF em memória. Troca-se nos testes.
typedef PdfBytesViewer = Widget Function(BuildContext context, Uint8List bytes, String name);

Widget defaultPdfBytesViewer(BuildContext context, Uint8List bytes, String name) =>
    PdfViewer.data(bytes, sourceName: name);

/// Tela cheia com um PDF baixado da API (nunca no navegador). Mostra carregando,
/// erro com "Tentar de novo" e, na barra, o compartilhar.
class PdfViewerPage extends StatefulWidget {
  const PdfViewerPage({
    super.key,
    required this.title,
    required this.fileName,
    required this.load,
    this.viewerBuilder = defaultPdfBytesViewer,
    this.share = sharePdfBytes,
  });

  final String title;
  final String fileName;
  final Future<Uint8List> Function() load;
  final PdfBytesViewer viewerBuilder;
  final SharePdf share;

  @override
  State<PdfViewerPage> createState() => _PdfViewerPageState();
}

class _PdfViewerPageState extends State<PdfViewerPage> {
  Uint8List? _bytes;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final bytes = await widget.load();
      if (!mounted) return;
      setState(() => _bytes = bytes);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (bytes != null)
            Builder(
              builder: (buttonContext) => IconButton(
                tooltip: 'Compartilhar PDF',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(LucideIcons.share2),
                onPressed: () => widget.share(buttonContext, bytes, widget.fileName),
              ),
            ),
        ],
      ),
      body: bytes != null
          ? widget.viewerBuilder(context, bytes, widget.fileName)
          : _error != null
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Surface(
                    padding: const EdgeInsets.all(16),
                    child: AppAlert(
                      message: errorText(_error!, 'Não deu para abrir o PDF.'),
                      actionLabel: 'Tentar de novo',
                      onAction: _load,
                    ),
                  ),
                )
              : const Padding(
                  padding: EdgeInsets.all(16),
                  child: Surface(
                    padding: EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Baixando o PDF…'),
                        SizedBox(height: 12),
                        Skeleton(height: 16),
                        SizedBox(height: 8),
                        Skeleton(height: 16, width: 200),
                      ],
                    ),
                  ),
                ),
    );
  }
}
