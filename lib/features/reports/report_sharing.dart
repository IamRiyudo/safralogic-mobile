import 'dart:io';
import 'dart:ui';

import 'package:share_plus/share_plus.dart';

/// Abre a folha de compartilhar do sistema com o PDF e, se houver, o texto.
/// As telas recebem esta função por parâmetro, para o teste não abrir a folha.
typedef ShareReportPdf = Future<void> Function({
  required File file,
  String? text,
  String? subject,
  Rect? origin,
});

/// Implementação de verdade, com `share_plus` (`SharePlus.instance.share`).
/// [origin] é a posição do botão: o iPad exige para ancorar a folha.
Future<void> shareReportPdf({
  required File file,
  String? text,
  String? subject,
  Rect? origin,
}) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: 'application/pdf')],
      text: text,
      subject: subject,
      sharePositionOrigin: origin,
    ),
  );
}
