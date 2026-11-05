import 'dart:io';

import 'package:drift/drift.dart' show LazyDatabase;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/account_database.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/storage/json_store.dart';

void main() {
  late Directory base;
  late AccountFolder folder;
  late AccountDatabase databases;
  late DatabaseKeys keys;

  Future<int> savedRows() async {
    final db = await databases.current;
    return (await db.select(db.syncCursors).get()).length;
  }

  Future<void> saveRow(String entity) async {
    final db = await databases.current;
    await db.into(db.syncCursors).insert(
      SyncCursorsCompanion.insert(entity: entity),
    );
  }

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    base = await Directory.systemTemp.createTemp('contas_banco_');
    addTearDown(() => base.delete(recursive: true));
    folder = AccountFolder(() async => base);
    keys = DatabaseKeys();
    databases = AccountDatabase(
      folder: folder,
      keys: keys,
      baseDir: () async => base,
    );
    addTearDown(databases.closeAccount);
  });

  test('cada conta tem banco e chave próprios', () async {
    folder.open('conta-a');
    await saveRow('fazendas');
    databases.closeAccount();

    folder.open('conta-b');
    expect(await savedRows(), 0);
    databases.closeAccount();

    folder.open('conta-a');
    expect(await savedRows(), 1);
  });

  test('sem conta aberta não entrega banco', () {
    expect(() => databases.current, throwsStateError);
  });

  test('duas chamadas juntas abrem um banco só', () async {
    folder.open('conta-a');
    final first = databases.current;
    final second = databases.current;
    expect(identical(await first, await second), isTrue);
  });

  test('chave perdida: guarda o arquivo de lado e recomeça vazio', () async {
    folder.open('conta-a');
    await saveRow('fazendas');
    databases.closeAccount();
    await keys.delete(folder.name!);

    expect(await savedRows(), 0);
    expect(databases.recoveredFromLostKey.value, isTrue);
    final dir = Directory('${base.path}/contas/${folder.name}');
    final names = dir.listSync().map((f) => f.path.split('/').last);
    expect(names.where((n) => n.startsWith('app.db.ilegivel-')), isNotEmpty);
  });

  test('chave trocada no cofre não abre e não destrói o arquivo', () async {
    folder.open('conta-a');
    await saveRow('fazendas');
    databases.closeAccount();
    await keys.delete(folder.name!);
    await keys.create(folder.name!);

    expect(await savedRows(), 0);
    expect(databases.recoveredFromLostKey.value, isTrue);
  });

  test('erro passageiro ao abrir não troca a chave nem põe o arquivo de lado', () async {
    folder.open('conta-a');
    await saveRow('fazendas');
    databases.closeAccount();
    final file = File('${base.path}/contas/${folder.name}/app.db');
    final key = await keys.read(folder.name!);
    var failing = true;
    final flaky = AccountDatabase(
      folder: folder,
      keys: keys,
      baseDir: () async => base,
      opener: (f, k) => failing
          ? LazyDatabase(() async => throw const FileSystemException('disco ocupado'))
          : openEncrypted(f, k),
    );
    addTearDown(flaky.closeAccount);

    await expectLater(flaky.current, throwsA(isA<FileSystemException>()));

    expect(await file.exists(), isTrue);
    expect(await keys.read(folder.name!), key);
    expect(flaky.recoveredFromLostKey.value, isFalse);
    failing = false;
    final db = await flaky.current;
    expect((await db.select(db.syncCursors).get()).length, 1, reason: 'abre depois que o erro passa');
  });

  test('a conversa solta do assistente entra na pasta da conta', () async {
    final loose = File('${base.path}/assistant_conta-a.json')..writeAsStringSync('[]');

    folder.open('conta-a');
    final dir = await folder.current();

    expect(await loose.exists(), isFalse);
    expect(await File('${dir!.path}/assistant_conta-a.json').exists(), isTrue);
  });

  test('destruir apaga banco e chave da conta', () async {
    folder.open('conta-a');
    await saveRow('fazendas');
    final name = folder.name!;

    await databases.destroy();

    expect(Directory('${base.path}/contas/$name').existsSync(), isFalse);
    expect(await keys.read(name), isNull);
  });
}
