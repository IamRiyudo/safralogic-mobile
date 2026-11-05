import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// PDF escolhido no aparelho.
class PickedPdf {
  const PickedPdf({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// Abre o seletor de arquivos. Devolve `null` se a pessoa cancelar. Troca-se
/// nos testes, para não abrir o seletor do sistema.
typedef PickPdf = Future<PickedPdf?> Function();

/// `file_picker` 13: `pickFile` com `FileType.custom` e `allowedExtensions`
/// (a extensão só vale com o tipo `custom`); os bytes saem de `readAsBytes()`.
Future<PickedPdf?> pickPdfFromDevice() async {
  final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf']);
  if (file == null) return null;
  return PickedPdf(name: file.name, bytes: await file.readAsBytes());
}
