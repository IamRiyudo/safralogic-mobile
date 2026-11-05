import 'dart:io';
import 'dart:typed_data';

import '../../core/storage/json_store.dart';
import '../../core/uuid.dart';

/// Arquivos de laudo na pasta da conta aberta: o PDF escolhido que ainda não
/// subiu e o PDF baixado, guardado para abrir sem sinal.
///
/// Quem entra depois nunca enxerga nem envia o que a conta anterior deixou: a
/// pasta é a mesma do banco e das filas (`AccountFolder`).
class SoilFiles {
  SoilFiles(this._account);

  /// Pasta dos laudos da conta que [accountId] diz, aberta só quando um arquivo é usado.
  factory SoilFiles.ofAccount(String Function() accountId) =>
      SoilFiles(() => (AccountFolder()..open(accountId())).current());

  final Future<Directory?> Function() _account;

  Future<Directory> _dir(String sub) async {
    final account = await _account();
    if (account == null) throw StateError('Nenhuma conta aberta para guardar o laudo.');
    final dir = Directory('${account.path}/laudos/$sub');
    await dir.create(recursive: true);
    return dir;
  }

  /// Copia o PDF escolhido para a conta. O nome original é mantido (o servidor
  /// o guarda e o tipo do envio sai da extensão); a pasta única evita colisão.
  Future<File> copyIn(Uint8List bytes, String fileName) async {
    final dir = await _dir('envios/${newUuid()}');
    final file = File('${dir.path}/${_safeName(fileName)}');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<Uint8List> readUpload(String path) => File(path).readAsBytes();

  /// O PDF já baixado deste laudo, se houver.
  Future<Uint8List?> cached(String objectKey) async {
    final file = await _cacheFile(objectKey);
    return await file.exists() ? file.readAsBytes() : null;
  }

  Future<void> cache(String objectKey, Uint8List bytes) async {
    final file = await _cacheFile(objectKey);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(file.path);
  }

  Future<void> forget(String objectKey) async {
    final file = await _cacheFile(objectKey);
    if (await file.exists()) await file.delete();
  }

  /// Apaga a cópia de um envio que nunca subiu (laudo excluído antes de enviar).
  Future<void> removeUpload(String? path) async {
    if (path == null) return;
    final file = File(path);
    if (!await file.exists()) return;
    await file.delete();
    final dir = file.parent;
    if (await dir.exists() && (await dir.list().isEmpty)) await dir.delete();
  }

  Future<File> _cacheFile(String objectKey) async {
    final dir = await _dir('baixados');
    final flat = objectKey.replaceAll(RegExp(r'[/\\]'), '_');
    return File('${dir.path}/${_safeName(flat)}');
  }

  /// Só o último trecho, sem separador: o nome vem do aparelho ou do servidor.
  static String _safeName(String name) {
    final last = name.split(RegExp(r'[/\\]')).last.trim();
    return last.isEmpty || last == '.' || last == '..' ? 'laudo.pdf' : last;
  }
}
