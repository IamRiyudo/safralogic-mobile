import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../core/widgets/app_alert.dart';
import '../../core/widgets/surface.dart';
import '../common/error_text.dart';
import 'report_models.dart';
import 'report_sharing.dart';
import 'reports_repository.dart';

/// Monta o visor de um PDF já baixado. Troca-se nos testes.
typedef PdfViewerBuilder = Widget Function(BuildContext context, File file);

Widget defaultPdfViewer(BuildContext context, File file) => PdfViewer.file(file.path);

/// Tela cheia com o PDF do relatório. Baixa com o token do usuário (o PDF não
/// tem link aberto), guarda na pasta da conta e abre com o `pdfrx`. Depois de
/// baixado, abre sem sinal. O compartilhar fica na barra de cima.
class ReportPdfPage extends StatefulWidget {
  const ReportPdfPage({
    super.key,
    required this.report,
    required this.repository,
    this.viewerBuilder = defaultPdfViewer,
    this.share = shareReportPdf,
  });

  final Report report;
  final ReportsRepository repository;
  final PdfViewerBuilder viewerBuilder;
  final ShareReportPdf share;

  @override
  State<ReportPdfPage> createState() => _ReportPdfPageState();
}

class _ReportPdfPageState extends State<ReportPdfPage> {
  File? _file;
  Object? _error;
  bool _loading = true;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final file = await widget.repository.downloadPdf(widget.report);
      if (!mounted) return;
      setState(() {
        _file = file;
        _loading = false;
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _share(BuildContext buttonContext) async {
    final file = _file;
    if (file == null || _sharing) return;
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    setState(() => _sharing = true);
    try {
      await widget.share(file: file, subject: widget.report.type.label, origin: origin);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.report.type.label, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (file != null)
            Builder(
              builder: (buttonContext) => IconButton(
                tooltip: 'Compartilhar PDF',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: _sharing ? null : () => _share(buttonContext),
                icon: const Icon(LucideIcons.share2),
              ),
            ),
        ],
      ),
      body: _body(context, file),
    );
  }

  static String _message(Object error) => reportPdfErrorText(error, 'Não deu para abrir o PDF.');

  Widget _body(BuildContext context, File? file) {
    if (file != null) return widget.viewerBuilder(context, file);
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Surface(
          padding: EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Abrindo o PDF…'),
              SizedBox(height: 12),
              Skeleton(height: 16),
              SizedBox(height: 8),
              Skeleton(height: 16, width: 200),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Surface(
        padding: const EdgeInsets.all(16),
        child: AppAlert(
          message: _message(_error!),
          actionLabel: 'Tentar de novo',
          onAction: _load,
        ),
      ),
    );
  }
}

/// Sem o arquivo, o motivo escrito: na fila, ainda gerando, falhou ou sem sinal
/// para baixar. A tela do PDF e a do envio dizem o mesmo.
String reportPdfErrorText(Object error, String fallback) => switch (error) {
      ReportNotReadyException(queued: true) =>
        'Este relatório ainda está na fila. O PDF é gerado no servidor e aparece '
            'aqui quando o pedido subir, com sinal.',
      ReportNotReadyException() =>
        'Este relatório ainda está sendo gerado no servidor. O PDF aparece aqui '
            'quando ficar pronto.',
      ReportFailedException(:final failure) =>
        'O servidor não conseguiu gerar este relatório. '
            '${failure?.text ?? 'Peça de novo na lista de relatórios.'}',
      ReportNotCachedException() =>
        'Sem sinal, e este PDF ainda não foi baixado neste aparelho. Conecte-se '
            'uma vez para baixá-lo; depois ele abre sem sinal.',
      _ => errorText(error, fallback),
    };
