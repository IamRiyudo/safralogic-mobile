import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/storage/json_store.dart';
import 'package:safralogic_mobile/features/more/more_page.dart';

import 'support/visit_support.dart';

class _Auth extends FakeAuth {
  bool loggedOut = false;
  @override
  Future<void> logout() async => loggedOut = true;
}

void main() {
  late VisitStack stack;
  late Directory base;
  late AccountFolder folder;

  Future<void> open(
    WidgetTester tester, {
    required _Auth auth,
    bool withPending = true,
  }) async {
    stack = VisitStack();
    base = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('base_'),
    ))!;
    addTearDown(() => base.delete(recursive: true).catchError((_) => base));
    folder = AccountFolder(() async => base);
    await tester.runAsync(() async {
      folder.open('conta-a');
      stack.dir = (await folder.current())!;
      await stack.local.seed('fields', {
        'id': 3,
        'farmId': 1,
        'identification': 'Talhão 3',
      });
      await stack.local.seed(
        'visits',
        {
          'id': 90,
          'fieldId': 3,
          'title': 'V',
          'date': '2026-11-03',
          'status': 'OPEN',
        },
        parentEntity: 'fields',
        parentId: 3,
      );
      if (withPending) {
        final photo = File('${base.path}/foto.jpg')..writeAsBytesSync([1]);
        await stack.repository().create(
          fieldId: 3,
          title: 'Vistoria',
          date: DateTime(2026, 11, 3),
          clientRequestId: 'k',
          photoPaths: [photo.path],
        );
        await stack.repository().finalize(90);
      }
    });
    await stack.pump(
      tester,
      const Scaffold(body: MorePage()),
      auth: auth,
      folder: folder,
    );
  }

  testWidgets(
    'sem pendência: só avisa que os dados do aparelho serão apagados',
    (tester) async {
      await open(tester, auth: _Auth(), withPending: false);

      await tester.tap(find.text('Sair'));
      await tester.pumpAndSettle();

      expect(
        find.text('Os dados guardados neste aparelho serão apagados.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'com pendência: conta o que se perde, por tipo, e não sai antes do sim',
    (tester) async {
      final auth = _Auth();
      await open(tester, auth: auth);

      await tester.tap(find.text('Sair'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Há 1 visita, 1 finalização de visita ainda não enviadas. '
          'Se sair agora, elas serão perdidas.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(auth.loggedOut, isFalse);
      expect(await tester.runAsync(stack.local.outbox), isNotEmpty);
    },
  );

  testWidgets(
    'Sair apagando: foto, pasta da conta e sessão saem; o motor para antes',
    (tester) async {
      final auth = _Auth();
      await open(tester, auth: auth);
      final photo = File(
        (jsonDecode(
              (await tester.runAsync(stack.local.outbox))!
                  .firstWhere((e) => e.kind == 'photo')
                  .payloadJson,
            ) as Map)['filePath']
            as String,
      );
      expect(photo.existsSync(), isTrue);
      final accountDir = (await tester.runAsync(folder.current))!;
      expect(accountDir.existsSync(), isTrue);

      await tester.tap(find.text('Sair'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Sair'));
      // Cada passo de arquivo precisa de tempo de verdade antes de a tela seguir.
      for (var i = 0; i < 30 && !auth.loggedOut; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }

      expect(auth.loggedOut, isTrue);
      expect(photo.existsSync(), isFalse);
      expect(accountDir.existsSync(), isFalse);
    },
  );
}
