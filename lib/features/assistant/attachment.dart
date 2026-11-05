import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

import 'assistant_models.dart';

/// Mesmo limite do web: 10 MB viram ~13,4 MB em base64.
const maxAttachmentBytes = 10 * 1024 * 1024;

/// Extensões aceitas pelo backend (`TIPOS_ACEITOS_ANEXO` do web).
const attachmentExtensions = ['pdf', 'png', 'jpg', 'jpeg', 'txt', 'csv'];

const _mimeByExtension = {
  'pdf': 'application/pdf',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'txt': 'text/plain',
  'csv': 'text/csv',
};

class AttachmentException implements Exception {
  const AttachmentException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Valida o arquivo e o converte para base64 puro (sem `data:...;base64,`), que
/// é o que o backend espera em `fileBase64`. No celular o tipo vem da extensão.
Attachment buildAttachment(String name, Uint8List bytes) {
  final dot = name.lastIndexOf('.');
  final extension = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  final mime = _mimeByExtension[extension];
  if (mime == null) {
    throw const AttachmentException(
      'Tipo de arquivo não aceito. Use PDF, PNG, JPG, TXT ou CSV.',
    );
  }
  if (bytes.isEmpty) throw const AttachmentException('O arquivo está vazio.');
  if (bytes.length > maxAttachmentBytes) {
    throw const AttachmentException('O limite é 10 MB.');
  }
  return Attachment(name: name, base64: base64Encode(bytes), mimeType: mime);
}

/// Abre o seletor de arquivos do aparelho. `null` se a pessoa cancelou. O
/// tamanho é conferido antes de ler o arquivo na memória.
Future<Attachment?> pickAttachment() async {
  final file = await FilePicker.pickFile(
    type: FileType.custom,
    allowedExtensions: attachmentExtensions,
  );
  if (file == null) return null;
  final size = await file.length();
  if (size != null && size > maxAttachmentBytes) {
    throw const AttachmentException('O limite é 10 MB.');
  }
  return buildAttachment(file.name, await file.readAsBytes());
}
