import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';

const keyA = '00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff';
const keyB = 'ffeeddccbbaa99887766554433221100ffeeddccbbaa99887766554433221100';

void main() {
  late Directory dir;
  late File file;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('banco_');
    addTearDown(() => dir.delete(recursive: true));
    file = File('${dir.path}/app.db');
  });

  Future<void> writeSecret(String key) async {
    final db = AppDatabase(openEncrypted(file, key));
    await db.into(db.outboxEntries).insert(
      OutboxEntriesCompanion.insert(
        opId: 'op-1',
        entity: 'producer',
        localId: 'l-1',
        kind: 'create',
        payloadJson: '{"document":"12345678900-SEGREDO"}',
        createdAt: DateTime(2026, 11, 5),
      ),
    );
    await db.close();
  }

  test('o arquivo no disco não tem cabeçalho de SQLite nem o dado em claro', () async {
    await writeSecret(keyA);

    final bytes = await file.readAsBytes();
    expect(latin1.decode(bytes.sublist(0, 15)), isNot('SQLite format 3'));
    expect(latin1.decode(bytes).contains('SEGREDO'), isFalse);
  });

  test('a chave certa lê de volta', () async {
    await writeSecret(keyA);

    final db = AppDatabase(openEncrypted(file, keyA));
    final rows = await db.select(db.outboxEntries).get();
    await db.close();

    expect(rows.single.opId, 'op-1');
  });

  test('a chave errada não abre o banco', () async {
    await writeSecret(keyA);

    final db = AppDatabase(openEncrypted(file, keyB));
    await expectLater(db.select(db.outboxEntries).get(), throwsA(anything));
    await db.close();
  });
}
