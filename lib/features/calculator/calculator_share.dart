import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

/// Abre a folha de compartilhamento do sistema com um arquivo gerado na hora.
///
/// `XFile.fromData` ignora o `name` na maioria das plataformas; o nome certo
/// vai em `fileNameOverrides` (documentação do share_plus). No iPad a folha é
/// um popover e precisa do retângulo do botão em `sharePositionOrigin`.
Future<void> shareBytes(
  BuildContext context, {
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
}) async {
  final box = context.findRenderObject() as RenderBox?;
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: mimeType)],
      fileNameOverrides: [fileName],
      sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
    ),
  );
}
