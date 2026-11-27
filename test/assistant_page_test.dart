import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/assistant/assistant_page.dart';
import 'package:safralogic_mobile/features/assistant/assistant_models.dart';
import 'package:safralogic_mobile/features/assistant/attachment.dart';

import 'support/fake_stream_backend.dart';

void main() {
  late FakeStreamBackend backend;

  setUp(() => backend = FakeStreamBackend());

  Future<void> pumpPage(
    WidgetTester tester, {
    Future<Attachment?> Function()? pickFile,
    bool disableAnimations = false,
    double width = 390,
  }) async {
    await pumpWithStreamBackend(
      tester,
      AssistantPage(pickFile: pickFile),
      backend,
      width: width,
      disableAnimations: disableAnimations,
    );
    await tester.pump(const Duration(milliseconds: 10));
  }

  /// O Dio e o cofre de tokens usam futuros reais: dá tempo real a eles e
  /// depois avança o relógio falso, que dispara o lote de 60 ms da resposta.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 2; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
  }

  Future<void> tapSend(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('Enviar'));
    await settle(tester);
  }

  /// Entrega um evento e deixa passar o lote de 60 ms que repinta a resposta.
  Future<void> deliver(WidgetTester tester, Map<String, Object?> event) async {
    backend.sendEvent(event);
    await settle(tester);
  }

  testWidgets('vazia: pergunta, atalhos e nenhuma chamada ao backend', (
    tester,
  ) async {
    await pumpPage(tester);

    expect(find.text('Como posso ajudar na sua safra?'), findsOneWidget);
    expect(find.text('Calagem V% soja'), findsOneWidget);
    expect(find.text('Ferramentas'), findsOneWidget);
    expect(backend.requests, isEmpty);
    // Enviar fica desligado sem texto.
    final send = tester.widget<FilledButton>(
      find.ancestor(
        of: find.bySemanticsLabel('Enviar'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(send.onPressed, isNull);
  });

  testWidgets(
    'pergunta, resposta em pedaços com cartão de ferramenta e markdown',
    (tester) async {
      await pumpPage(tester);
      await type(tester, 'Quanto de gesso?');
      await tapSend(tester);

      expect(find.text('Quanto de gesso?'), findsOneWidget);
      expect(find.text('Pensando…'), findsOneWidget);
      expect(backend.requests.single.body['message'], 'Quanto de gesso?');
      // Durante a resposta o campo fica travado e o botão vira "Parar".
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      expect(find.bySemanticsLabel('Parar'), findsOneWidget);

      await deliver(tester, {
        'event': 'tool_start',
        'tool': 'calcular_gessagem',
        'label': 'Cálculo de gessagem',
        'loading': 'Calculando a gessagem…',
        'icon': 'calculator',
      });
      expect(find.text('Cálculo de gessagem'), findsOneWidget);
      expect(find.text('Calculando a gessagem…'), findsOneWidget);
      expect(find.text('Pensando…'), findsNothing);

      await deliver(tester, {
        'delta': 'Aplique **2 t/ha**:\n\n- cobertura\n- sem incorporar',
      });
      await deliver(tester, {
        'event': 'tool_done',
        'tool': 'calcular_gessagem',
      });
      expect(find.text('Concluído'), findsOneWidget);
      expect(
        find.textContaining('Aplique 2 t/ha:', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('cobertura'), findsOneWidget);

      await tester.runAsync(backend.finish);
      await settle(tester);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
      expect(find.bySemanticsLabel('Enviar'), findsOneWidget);
    },
  );

  testWidgets('atalho da tela vazia envia a pergunta pronta', (tester) async {
    await pumpPage(tester);
    await tester.tap(find.text('Adubação NPK'));
    await settle(tester);

    expect(
      backend.requests.single.body['message'],
      'Recomende adubação NPK para milho com P=8 K=60',
    );
    await tester.runAsync(backend.finish);
    await settle(tester);
  });

  testWidgets(
    'sem sinal: aviso inline pedindo conexão, e "Tentar de novo" refaz',
    (tester) async {
      backend.failWith = DioExceptionType.connectionError;
      await pumpPage(tester);
      await type(tester, 'oi');
      await tapSend(tester);
      await settle(tester);

      expect(
        find.text(
          'O assistente precisa de conexão. Verifique o sinal e tente de novo.',
        ),
        findsOneWidget,
      );
      expect(find.text('Tentar de novo'), findsOneWidget);

      backend.failWith = null;
      await tester.tap(find.text('Tentar de novo'));
      await settle(tester);
      await deliver(tester, {'delta': 'de volta'});
      await tester.runAsync(backend.finish);
      await settle(tester);

      expect(find.text('Tentar de novo'), findsNothing);
      expect(find.text('de volta'), findsOneWidget);
      expect(find.text('oi'), findsOneWidget, reason: 'a pergunta não duplica');
    },
  );

  testWidgets('Parar mantém o texto que chegou e avisa que foi interrompida', (
    tester,
  ) async {
    await pumpPage(tester);
    await type(tester, 'longa');
    await tapSend(tester);
    await deliver(tester, {'delta': 'primeira parte'});

    await tester.tap(find.bySemanticsLabel('Parar'));
    await settle(tester);

    expect(find.text('primeira parte'), findsOneWidget);
    expect(find.text('Resposta interrompida.'), findsOneWidget);
    expect(find.bySemanticsLabel('Enviar'), findsOneWidget);
  });

  testWidgets(
    'anexo: aparece como item, trava o texto e vai em base64 com o tipo',
    (tester) async {
      await pumpPage(
        tester,
        pickFile: () async =>
            buildAttachment('solo.pdf', Uint8List.fromList([1, 2, 3])),
      );
      await tester.tap(find.byTooltip('Anexar arquivo'));
      await settle(tester);

      expect(find.text('solo.pdf'), findsOneWidget);
      expect(
        find.textContaining('o texto digitado não é enviado'),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);

      await tapSend(tester);
      final body = backend.requests.single.body;
      expect(body['fileBase64'], 'AQID');
      expect(body['mimeType'], 'application/pdf');
      expect(body['message'], '');
      expect(
        find.text('solo.pdf'),
        findsOneWidget,
        reason: 'o nome fica na pergunta',
      );
      await tester.runAsync(backend.finish);
      await settle(tester);
    },
  );

  testWidgets('arquivo inválido: erro inline e nada é enviado', (tester) async {
    await pumpPage(
      tester,
      pickFile: () async => buildAttachment('virus.exe', Uint8List(4)),
    );
    await tester.tap(find.byTooltip('Anexar arquivo'));
    await settle(tester);

    expect(find.textContaining('Tipo de arquivo não aceito'), findsOneWidget);
    expect(backend.requests, isEmpty);
  });

  testWidgets('remover o anexo devolve o campo de texto', (tester) async {
    await pumpPage(
      tester,
      pickFile: () async => buildAttachment('a.csv', Uint8List.fromList([1])),
    );
    await tester.tap(find.byTooltip('Anexar arquivo'));
    await settle(tester);
    await tester.tap(find.byTooltip('Remover anexo'));
    await tester.pump();

    expect(find.text('a.csv'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);
  });

  testWidgets(
    'comandos do composer têm 44 px e o campo tem rótulo para leitor de tela',
    (tester) async {
      await pumpPage(tester);
      final attach = tester.getSize(
        find.ancestor(
          of: find.byTooltip('Anexar arquivo'),
          matching: find.byType(IconButton),
        ),
      );
      expect(attach.width, greaterThanOrEqualTo(44));
      expect(attach.height, greaterThanOrEqualTo(44));
      final send = tester.getSize(
        find.ancestor(
          of: find.bySemanticsLabel('Enviar'),
          matching: find.byType(FilledButton),
        ),
      );
      expect(send.width, greaterThanOrEqualTo(44));
      expect(send.height, greaterThanOrEqualTo(44));
      expect(
        find.bySemanticsLabel('Mensagem para o assistente'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'menos movimento: aguardando mostra ícone parado, não indicador girando',
    (tester) async {
      await pumpPage(tester, disableAnimations: true);
      await type(tester, 'oi');
      await tapSend(tester);

      expect(find.text('Pensando…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.runAsync(backend.finish);
      await settle(tester);
    },
  );

  testWidgets('animação normal: aguardando mostra o indicador', (tester) async {
    await pumpPage(tester);
    await type(tester, 'oi');
    await tapSend(tester);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.runAsync(backend.finish);
    await settle(tester);
  });

  testWidgets('apagar a conversa pede confirmação e só apaga depois do sim', (
    tester,
  ) async {
    await pumpPage(tester);
    await type(tester, 'oi');
    await tapSend(tester);
    await deliver(tester, {'delta': 'olá'});
    await tester.runAsync(backend.finish);
    await settle(tester);

    await tester.tap(find.byTooltip('Apagar a conversa'));
    await tester.pumpAndSettle();
    expect(find.text('Apagar a conversa?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('olá'), findsOneWidget);

    await tester.tap(find.byTooltip('Apagar a conversa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apagar'));
    await tester.pumpAndSettle();
    expect(find.text('olá'), findsNothing);
    expect(find.text('Como posso ajudar na sua safra?'), findsOneWidget);
  });

  testWidgets('em 320 px nada estoura a largura, com resposta longa', (
    tester,
  ) async {
    await pumpPage(tester, width: 320);
    await type(
      tester,
      'pergunta com um nome de talhão muito comprido para quebrar linha no balão',
    );
    await tapSend(tester);
    await deliver(tester, {
      'delta':
          'Resposta ${'longa ' * 40}\n\n```\nlinha de código bem comprida ${'x' * 60}\n```',
    });
    await tester.runAsync(backend.finish);
    await settle(tester);

    expect(tester.takeException(), isNull);
  });
}
