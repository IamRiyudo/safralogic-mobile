import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

/// Folha de compartilhar do sistema com um PDF em memória. O nome certo vai em
/// `fileNameOverrides` e, no iPad, o retângulo do botão ancora o popover
/// (documentação do share_plus). Tela recebe a função por parâmetro para o
/// teste não abrir a folha.
typedef SharePdf = Future<void> Function(BuildContext context, Uint8List bytes, String fileName);

Future<void> sharePdfBytes(BuildContext context, Uint8List bytes, String fileName) async {
  final box = context.findRenderObject() as RenderBox?;
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: 'application/pdf')],
      fileNameOverrides: [fileName],
      sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
    ),
  );
}
