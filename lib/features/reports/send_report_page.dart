import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../app_scope.dart';
import '../../core/sync/engine/sync_coordinator.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/form_parts.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/surface.dart';
import 'report_models.dart';
import 'report_pdf_page.dart';
import 'report_sharing.dart';
import 'reports_repository.dart';

/// Enviar o relatório ao produtor (`EnviarRelatorioDialog` do web). O web abre
/// `wa.me` ou `mailto:`; no celular a saída é a folha de compartilhar do
/// sistema, que leva o PDF junto (o link `wa.me` não anexa arquivo). O contato
/// do produtor (do aparelho) aparece como lembrete e a mensagem sai pronta para
/// editar. Quem envia é outro aplicativo, então enviar exige sinal.
class SendReportPage extends StatefulWidget {
  const SendReportPage({
    super.key,
    required this.report,
    required this.repository,
    required this.fieldName,
    this.share = shareReportPdf,
  });

  final Report report;
  final ReportsRepository repository;

  /// Nome do talhão, que entra na mensagem.
  final String fieldName;
  final ShareReportPdf share;

  @override
  State<SendReportPage> createState() => _SendReportPageState();
}

class _SendReportPageState extends State<SendReportPage> {
  final _message = TextEditingController();
  final _subject = TextEditingController();
  ProducerContact? _producer;
  bool _loadingProducer = true;
  bool _edited = false;
  bool _sending = false;
  String? _error;

  String get _kind => widget.report.type.label.toLowerCase();

  String get _defaultSubject => '${widget.report.type.label} - ${widget.fieldName}';

  String _greeting(String? name) =>
      'Olá${name == null || name.isEmpty ? '' : ', $name'}! Segue o $_kind do talhão '
      '${widget.fieldName}. Qualquer dúvida, estou à disposição.';

  static const _noSignal = 'Sem sinal. Para enviar por WhatsApp ou e-mail é preciso '
      'estar conectado, porque quem envia é o outro aplicativo. Conecte-se e tente de novo.';

  @override
  void initState() {
    super.initState();
    _message.text = _greeting(null);
    _subject.text = _defaultSubject;
    _loadProducer();
  }

  @override
  void dispose() {
    _message.dispose();
    _subject.dispose();
    super.dispose();
  }

  Future<void> _loadProducer() async {
    final producer = await widget.repository.producerOfFarm(widget.report.farmId);
    if (!mounted) return;
    setState(() {
      _producer = producer;
      _loadingProducer = false;
      if (!_edited) _message.text = _greeting(producer?.name);
    });
  }

  Future<void> _send(BuildContext buttonContext) async {
    if (_sending) return;
    final report = widget.report;
    if (report.pending) {
      setState(() => _error = 'Este relatório ainda está na fila. Envie depois que o PDF '
          'for gerado no servidor, com sinal.');
      return;
    }
    if (AppScope.of(buttonContext).coordinator?.activity == SyncActivity.offline) {
      setState(() => _error = _noSignal);
      return;
    }
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final file = await widget.repository.downloadPdf(widget.report);
      await widget.share(
        file: file,
        text: _message.text.trim(),
        subject: _subject.text.trim(),
        origin: origin,
      );
    } on ReportNotCachedException {
      if (mounted) setState(() => _error = _noSignal);
    } on Exception catch (e) {
      if (mounted) setState(() => _error = reportPdfErrorText(e, 'Não deu para preparar o PDF.'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final producer = _producer;
    return DiscardGuard(
      dirty: _edited || _subject.text != _defaultSubject,
      what: 'a mensagem',
      message: 'O texto que você mudou será perdido.',
      child: Scaffold(
        appBar: AppBar(title: const Text('Enviar ao produtor')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null) ...[
              AppAlert(message: _error!),
              const SizedBox(height: 16),
            ],
            Surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SurfaceTitle('Para quem'),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: _loadingProducer
                        ? const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Skeleton(height: 16),
                              SizedBox(height: 8),
                              Skeleton(height: 16, width: 160),
                            ],
                          )
                        : producer == null
                            ? const AppAlert(
                                kind: AlertKind.warning,
                                message: 'Não achamos o contato do produtor. Escolha quem '
                                    'recebe na folha de compartilhar.',
                              )
                            : Column(
                                children: [
                                  DetailLine(label: 'Produtor', value: producer.name),
                                  DetailLine(label: 'WhatsApp', value: producer.whatsapp),
                                  DetailLine(label: 'E-mail', value: producer.email),
                                ],
                              ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SurfaceTitle('Mensagem'),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const FieldLabel('Assunto (para e-mail)'),
                        AppTextField(
                          controller: _subject,
                          textInputAction: TextInputAction.next,
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 16),
                        const FieldLabel('Texto'),
                        AppTextField(
                          controller: _message,
                          multiline: true,
                          textCapitalization: TextCapitalization.sentences,
                          onChanged: (_) => setState(() => _edited = true),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Surface(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Builder(
                    builder: (buttonContext) => FilledButton.icon(
                      onPressed: _sending ? null : () => _send(buttonContext),
                      icon: const Icon(LucideIcons.send, size: 18),
                      label: Text(_sending ? 'Preparando o PDF…' : 'Compartilhar PDF e mensagem'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Abre a folha de compartilhar do celular com o PDF anexado. '
                    'Escolha o WhatsApp ou o e-mail e o contato lá. Precisa de sinal.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
