import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart';
// O banco roda em outro isolate e o erro do SQLite chega como DriftRemoteException, que só existe aqui no drift 2.x.
// O drift 3 remove este import (drift.simonbinder.eu/guides/upgrading); ao migrar, trocar por sqliteConnectionPool.
// ignore: experimental_member_use
import 'package:drift/remote.dart' show DriftRemoteException;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/common.dart' show SqliteException;

import '../storage/account_session.dart';
import '../storage/json_store.dart';
import 'app_database.dart';

/// Chave de 32 bytes do banco de cada conta, guardada no cofre do aparelho.
class DatabaseKeys {
  DatabaseKeys([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  /// Disponível depois do primeiro desbloqueio: a sincronização roda com o
  /// aparelho bloqueado, e a chave nunca sai deste aparelho.
  static const _ios = IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  );

  String _entry(String account) => 'db_key_$account';

  Future<String?> read(String account) =>
      _storage.read(key: _entry(account), iOptions: _ios);

  Future<String> create(String account) async {
    final random = Random.secure();
    final key = List.generate(
      32,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await _storage.write(key: _entry(account), value: key, iOptions: _ios);
    return key;
  }

  Future<void> delete(String account) =>
      _storage.delete(key: _entry(account), iOptions: _ios);
}

typedef DatabaseOpener = QueryExecutor Function(File file, String hexKey);

/// Banco da conta aberta. Abre sob demanda e fecha quando a conta sai.
class AccountDatabase implements AccountBound {
  AccountDatabase({
    required this._folder,
    DatabaseKeys? keys,
    Future<Directory> Function()? baseDir,
    DatabaseOpener? opener,
  }) : _keys = keys ?? DatabaseKeys(),
       _baseDir = baseDir ?? getApplicationSupportDirectory,
       _opener = opener ?? openEncrypted;

  final AccountFolder _folder;
  final DatabaseKeys _keys;
  final Future<Directory> Function() _baseDir;
  final DatabaseOpener _opener;

  /// SQLITE_NOTADB: é como o sqlite3mc responde a uma chave errada.
  static const _notADatabase = 26;

  Future<AppDatabase>? _opening;
  String? _openedFor;

  /// Arquivo que não abriu com a chave guardada: foi posto de lado, sem apagar.
  /// O app precisa baixar tudo de novo, e a tela avisa.
  final recoveredFromLostKey = ValueNotifier<bool>(false);

  Future<AppDatabase> get current {
    final account = _folder.name;
    if (account == null) throw StateError('Nenhuma conta aberta.');
    if (_openedFor != account) {
      _openedFor = account;
      _opening = _open(account).catchError((Object error) {
        // Erro passageiro: a próxima leitura tenta abrir de novo.
        _openedFor = null;
        _opening = null;
        throw error;
      });
    }
    return _opening!;
  }

  Future<File> _fileOf(String account) async {
    final dir = Directory('${(await _baseDir()).path}/contas/$account');
    await dir.create(recursive: true);
    return File('${dir.path}/app.db');
  }

  Future<AppDatabase> _open(String account) async {
    final file = await _fileOf(account);
    final key = await _keys.read(account);
    if (key == null) {
      if (await file.exists()) await _setAside(file);
      return _connect(file, await _keys.create(account));
    }
    try {
      return await _connect(file, key);
    } on Exception catch (e) {
      // Só a chave errada põe o arquivo de lado: disco cheio ou banco ocupado
      // passam, e trocar a chave deixaria a fila ilegível para sempre.
      if (!_isWrongKey(e)) rethrow;
      await _setAside(file);
      return _connect(file, await _keys.create(account));
    }
  }

  /// O banco roda em outro isolate: o erro do SQLite chega embrulhado.
  static bool _isWrongKey(Exception error) {
    final cause = error is DriftRemoteException ? error.remoteCause : error;
    return cause is SqliteException && cause.resultCode == _notADatabase;
  }

  /// Força a primeira leitura aqui, onde dá para reagir a um arquivo ilegível.
  Future<AppDatabase> _connect(File file, String key) async {
    final db = AppDatabase(_opener(file, key));
    try {
      await db.customSelect('SELECT 1').get();
      return db;
    } on Exception {
      await db.close();
      rethrow;
    }
  }

  Future<void> _setAside(File file) async {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    await file.rename('${file.path}.ilegivel-$stamp');
    recoveredFromLostKey.value = true;
  }

  @override
  void closeAccount() {
    final opening = _opening;
    _opening = null;
    _openedFor = null;
    opening?.then((db) => db.close()).ignore();
  }

  /// Apaga banco, chave e pasta da conta aberta: sair sem pendências.
  Future<void> destroy() async {
    final account = _folder.name;
    if (account == null) return;
    final opening = _opening;
    _opening = null;
    _openedFor = null;
    await (await opening)?.close();
    final file = await _fileOf(account);
    await file.parent.delete(recursive: true);
    await _keys.delete(account);
  }
}
