import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/storage/account_session.dart';
import 'package:safralogic_mobile/core/storage/json_store.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';

/// Servidor que segura cada resposta até o teste soltar.
class HeldServer implements HttpClientAdapter {
  final List<String> paths = [];
  final List<Completer<void>> held = [];
  Object? body = const {'content': [], 'id': 1};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add(options.path);
    final gate = Completer<void>();
    held.add(gate);
    await gate.future;
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  Future<void> waitForRequest(int count) async {
    while (paths.length < count) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  void releaseAll() {
    for (final gate in held) {
      if (!gate.isCompleted) gate.complete();
    }
  }

  @override
  void close({bool force = false}) {}
}

class _Bound implements AccountBound {
  int closed = 0;
  @override
  void closeAccount() => closed++;
}

class _SlowRepository extends AgendaRepository {
  _SlowRepository(this._gate);

  final Future<void> _gate;

  @override
  Future<AgendaSnapshot> sync({bool Function()? isCurrent}) async {
    await _gate;
    return AgendaSnapshot(
      syncedAt: DateTime(2026),
      farms: const [],
      fields: const [],
      operations: const [],
      visits: const [],
    );
  }
}

void main() {
  late Directory base;
  late AccountFolder folder;
  late JsonStore store;

  setUp(() async {
    base = await Directory.systemTemp.createTemp('contas_');
    addTearDown(() => base.delete(recursive: true));
    folder = AccountFolder(() async => base);
    store = JsonStore.ofAccount(folder);
  });

  group('pasta por conta', () {
    test('uma conta nunca lê o que a outra guardou', () async {
      folder.open('conta-a');
      await store.write('fila_envios', ['da conta a']);

      folder.open('conta-b');
      expect(await store.read('fila_envios'), isNull);

      folder.open('conta-a');
      expect(await store.read('fila_envios'), ['da conta a']);
    });

    test('sem conta aberta nada é lido nem gravado', () async {
      folder.open('conta-a');
      await store.write('agenda', ['guardado']);
      folder.close();

      expect(await store.read('agenda'), isNull);
      await expectLater(store.write('agenda', ['outro']), throwsStateError);
      await store.delete('agenda');

      folder.open('conta-a');
      expect(await store.read('agenda'), ['guardado']);
    });

    test('identificador estranho não sai da pasta de contas', () async {
      folder.open('../../fora');
      await store.write('agenda', ['ok']);

      expect(File('${base.path}/../fora/agenda.json').existsSync(), isFalse);
      final dir = await folder.current();
      expect(dir!.parent.path, '${base.path}/contas');
    });

    test('a primeira conta adota a fila solta e apaga o retrato sem dono', () async {
      File('${base.path}/fila_envios.json').writeAsStringSync('["pendente"]');
      File('${base.path}/agenda.json').writeAsStringSync('{"sem":"dono"}');

      folder.open('conta-a');

      expect(await store.read('fila_envios'), ['pendente']);
      expect(await store.read('agenda'), isNull);
      expect(File('${base.path}/fila_envios.json').existsSync(), isFalse);
      expect(File('${base.path}/agenda.json').existsSync(), isFalse);
    });

    test('fila solta não sobrescreve a que a conta já tem', () async {
      folder.open('conta-a');
      await store.write('fila_envios', ['da conta']);
      folder.close();
      File('${base.path}/fila_envios.json').writeAsStringSync('["solta"]');

      folder.open('conta-a');

      expect(await store.read('fila_envios'), ['da conta']);
    });
  });

  group('troca de conta', () {
    test('sessão expirada fecha tudo; outra pessoa abre a própria pasta', () async {
      final changes = ValueNotifier<String?>(null);
      final bound = _Bound();
      AccountSession(
        changes: changes,
        accountId: () => changes.value,
        folder: folder,
        bound: [bound],
      );

      changes.value = 'conta-a';
      await store.write('agenda', ['de a']);
      changes.value = null;

      expect(bound.closed, 1);
      expect(await store.read('agenda'), isNull);

      changes.value = 'conta-b';
      expect(await store.read('agenda'), isNull);
    });

    test('resposta atrasada da agenda não entra na conta seguinte', () async {
      final gate = Completer<void>();
      final agenda = AgendaController(_SlowRepository(gate.future));

      final refreshing = agenda.refresh();
      agenda.closeAccount();
      gate.complete();
      await refreshing;

      expect(agenda.snapshot, isNull);
    });
  });
}
