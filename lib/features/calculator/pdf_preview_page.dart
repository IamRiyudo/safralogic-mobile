import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/surface.dart';
import '../common/error_text.dart';
import 'calculator_repository.dart';
import 'calculator_share.dart';

/// Monta o visor do PDF. Os testes trocam por um texto, porque o PDFium nativo
/// não existe no `flutter test`.
@visibleForTesting
Widget Function(Uint8List bytes, String name) calculationPdfViewer =
    (bytes, name) => PdfViewer.data(bytes, sourceName: name);

/// Recomendação em PDF de um cálculo gravado; abre no visor e pode ser
/// compartilhada. Com sinal é o documento oficial do servidor, com o bloco de
/// assinatura do responsável técnico. Sem sinal é uma prévia montada no
/// aparelho, avisada na tela, marcada em toda página e com outro nome de arquivo.
class CalculationPdfPage extends StatefulWidget {
  const CalculationPdfPage({super.key, required this.calculation});

  final SavedCalculation calculation;

  @override
  State<CalculationPdfPage> createState() => _CalculationPdfPageState();
}

class _CalculationPdfPageState extends State<CalculationPdfPage> {
  Future<GeneratedFile>? _file;

  String _fileName(GeneratedFile file) => file.onDevice
      ? 'previa-gerada-no-aparelho-calculo-${widget.calculation.id}.pdf'
      : 'recomendacao-calculo-${widget.calculation.id}.pdf';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _file ??= CalculatorRepository.of(context).pdf(widget.calculation.id);
  }

  void _retry() => setState(() {
        _file = CalculatorRepository.of(context).pdf(widget.calculation.id);
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.calculation.methodLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          Builder(
            builder: (buttonContext) => IconButton(
              tooltip: 'Compartilhar PDF',
              icon: const Icon(LucideIcons.share2),
              onPressed: () async {
                final toast = AppToast.of(context);
                try {
                  final file = await _file;
                  if (file == null || !buttonContext.mounted) return;
                  await shareBytes(buttonContext, bytes: file.bytes, fileName: _fileName(file), mimeType: 'application/pdf');
                } on Exception catch (e) {
                  toast.show(errorText(e, 'Não foi possível compartilhar o PDF.'), kind: ToastKind.error);
                }
              },
            ),
          ),
        ],
      ),
      body: FutureBuilder<GeneratedFile>(
        future: _file,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: AppAlert(
                message: errorText(snapshot.error!, 'Não foi possível abrir o PDF.'),
                actionLabel: 'Tentar de novo',
                onAction: _retry,
              ),
            );
          }
          final data = snapshot.data;
          if (data == null) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Skeleton(height: 320, radius: 16),
            );
          }
          final viewer = calculationPdfViewer(data.bytes, _fileName(data));
          if (!data.onDevice) return viewer;
          return Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: AppAlert(
                  kind: AlertKind.info,
                  message: 'Prévia gerada no aparelho, sem sinal. Serve para consulta no campo e não vale como o '
                      'documento oficial, que sai do servidor quando houver sinal.',
                ),
              ),
              Expanded(child: viewer),
            ],
          );
        },
      ),
    );
  }
}
