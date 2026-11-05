import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Pasta da conta aberta no aparelho.
///
/// Cada conta tem a sua: quem entra depois nunca enxerga nem envia o que a
/// anterior deixou. Sem conta aberta não existe pasta, e nada é gravado.
class AccountFolder {
  AccountFolder([Future<Directory> Function()? baseDir])
    : _baseDir = baseDir ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _baseDir;

  /// Filas de antes das pastas por conta: só o aparelho tem esses envios.
  static const _unsentFiles = ['fila_visitas', 'fila_envios'];

  /// Retrato de antes das pastas por conta: dá para baixar de novo.
  static const _rebuildableFiles = ['agenda'];

  String? _name;
  Future<void> _ready = Future.value();

  void open(String accountId) {
    final name = base64Url.encode(utf8.encode(accountId));
    _name = name;
    _ready = _prepare(name, accountId);
  }

  void close() => _name = null;

  /// Nome da pasta da conta aberta; serve também para o banco da conta.
  String? get name => _name;

  /// Pasta da conta aberta, ou nada se ninguém estiver dentro.
  Future<Directory?> current() async {
    await _ready;
    final name = _name;
    if (name == null) return null;
    return _dirOf(name);
  }

  Future<Directory> _dirOf(String name) async =>
      Directory('${(await _baseDir()).path}/contas/$name');

  /// A primeira conta depois da atualização adota as filas soltas, para não
  /// perder envio. O retrato solto é apagado: ele não sabe de quem é.
  Future<void> _prepare(String name, String accountId) async {
    final base = await _baseDir();
    final dir = await _dirOf(name);
    await dir.create(recursive: true);
    for (final file in _unsentFiles) {
      final loose = File('${base.path}/$file.json');
      final owned = File('${dir.path}/$file.json');
      if (await loose.exists() && !await owned.exists()) {
        await loose.rename(owned.path);
      }
    }
    for (final file in _rebuildableFiles) {
      final loose = File('${base.path}/$file.json');
      if (await loose.exists()) await loose.delete();
    }
    // A conversa com o assistente tem dono: entra na pasta dele e sai junto no "Sair".
    final chat = File('${base.path}/assistant_$accountId.json');
    final ownedChat = File('${dir.path}/assistant_$accountId.json');
    if (await chat.exists() && !await ownedChat.exists()) {
      await chat.rename(ownedChat.path);
    }
  }
}

/// Guarda dados em arquivos JSON dentro da pasta do app.
///
/// É o armazenamento local mais simples possível, suficiente para a agenda e
/// para a fila de envio. Pode ser trocado pelo banco Drift (SQLite) depois sem
/// mudar as telas, porque elas só falam com os repositórios.
class JsonStore {
  JsonStore([Future<Directory> Function()? baseDir])
    : _dir = (baseDir ?? getApplicationDocumentsDirectory);

  /// Dados de uma pessoa: ficam na pasta da conta aberta.
  JsonStore.ofAccount(AccountFolder folder) : _dir = folder.current;

  final Future<Directory?> Function() _dir;

  Future<File?> _file(String name) async {
    final dir = await _dir();
    return dir == null ? null : File('${dir.path}/$name.json');
  }

  Future<Object?> read(String name) async {
    final file = await _file(name);
    if (file == null || !await file.exists()) return null;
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
    if (file == null) throw StateError('Nenhuma conta aberta para gravar $name.');
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(value), flush: true);
    await tmp.rename(file.path);
  }

  Future<void> delete(String name) async {
    final file = await _file(name);
    if (file != null && await file.exists()) await file.delete();
  }
}
