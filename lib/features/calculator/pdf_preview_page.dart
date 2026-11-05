import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../app_scope.dart';
import '../../core/widgets/app_alert.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/surface.dart';
import '../common/error_text.dart';
import 'calculator_repository.dart';
import 'calculator_share.dart';

/// Recomendação em PDF de um cálculo gravado, com o bloco de assinatura do
/// responsável técnico; abre no visor e pode ser compartilhada.
class CalculationPdfPage extends StatefulWidget {
  const CalculationPdfPage({super.key, required this.calculation});

  final SavedCalculation calculation;

  @override
  State<CalculationPdfPage> createState() => _CalculationPdfPageState();
}

class _CalculationPdfPageState extends State<CalculationPdfPage> {
  Future<Uint8List>? _bytes;

  String get _fileName => 'recomendacao-calculo-${widget.calculation.id}.pdf';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bytes ??= CalculatorRepository(AppScope.of(context).api.dio).pdf(widget.calculation.id);
  }

  void _retry() => setState(() {
        _bytes = CalculatorRepository(AppScope.of(context).api.dio).pdf(widget.calculation.id);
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
                  final bytes = await _bytes;
                  if (bytes == null || !buttonContext.mounted) return;
                  await shareBytes(buttonContext, bytes: bytes, fileName: _fileName, mimeType: 'application/pdf');
                } on Exception catch (e) {
                  toast.show(errorText(e, 'Não foi possível compartilhar o PDF.'), kind: ToastKind.error);
                }
              },
            ),
          ),
        ],
      ),
      body: FutureBuilder<Uint8List>(
        future: _bytes,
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
          return PdfViewer.data(data, sourceName: _fileName);
        },
      ),
    );
  }
}
