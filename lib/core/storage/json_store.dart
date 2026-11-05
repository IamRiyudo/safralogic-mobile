import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Guarda dados em arquivos JSON dentro da pasta do app.
///
/// É o armazenamento local mais simples possível, suficiente para a agenda e
/// para a fila de envio. Pode ser trocado pelo banco Drift (SQLite) depois sem
/// mudar as telas, porque elas só falam com os repositórios.
class JsonStore {
  JsonStore([Future<Directory> Function()? baseDir])
      : _baseDir = baseDir ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _baseDir;

  Future<File> _file(String name) async {
    final dir = await _baseDir();
    return File('${dir.path}/$name.json');
  }

  Future<Object?> read(String name) async {
    final file = await _file(name);
    if (!await file.exists()) return null;
    try {
      return jsonDecode(await file.readAsString());
    } on FormatException {
      return null;
    }
  }

  /// Grava num arquivo temporário e renomeia, para nunca deixar o arquivo
  /// pela metade se o app fechar no meio da gravação.
  Future<void> write(String name, Object value) async {
    final file = await _file(name);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(value), flush: true);
    await tmp.rename(file.path);
  }

  Future<void> delete(String name) async {
    final file = await _file(name);
    if (await file.exists()) await file.delete();
  }
}
