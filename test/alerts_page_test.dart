import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/alerts/alerts_bell.dart';
import 'package:safralogic_mobile/features/alerts/alerts_controller.dart';
import 'package:safralogic_mobile/features/alerts/alerts_page.dart';
import 'package:safralogic_mobile/features/alerts/alerts_repository.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';

import 'alerts_models_test.dart' show json;
import 'support/fake_backend.dart';
import 'support/onda7_support.dart' show dioFor;
import 'support/text_fit.dart';

/// Deixa a rede falsa responder fora do relógio do teste.
Future<void> _io(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 60));
  }
}

class _Env {
  _Env(this.backend, this.controller, this.opened);
  final FakeBackend backend;
  final AlertsController controller;
  final List<int> opened;
}

Future<_Env> _pump(
  WidgetTester tester, {
  required FakeHandler handler,
  double width = 390,
  bool bell = false,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await loadInter();

  final backend = FakeBackend(handler);
  final service = buildAuthService(backend);
  final auth = AuthController(service);
  final api = ApiClient(auth: service, onSessionExpired: auth.sessionExpired);
  final controller = AlertsController(AlertsRepository(dioFor(backend)));
  await tester.runAsync(controller.refreshCount);
  final opened = <int>[];
  await tester.pumpWidget(
    AppScope(
      auth: auth,
      api: api,
      agenda: AgendaController(AgendaRepository()),
      settings: AppSettings(),
      alerts: controller,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: bell
            ? Scaffold(appBar: AppBar(title: const Text('Topo'), actions: const [AlertsBell()]))
            : AlertsPage(
                repository: AlertsRepository(dioFor(backend)),
                controller: controller,
                openField: (_, id) => opened.add(id),
              ),
      ),
    ),
  );
  await _io(tester);
  return _Env(backend, controller, opened);
}

FakeReply _page(List<Map<String, dynamic>> items) => FakeReply(200, {
  'content': items,
  'page': {'number': 0, 'totalPages': 1, 'totalElements': items.length},
});

FakeHandler _server(List<Map<String, dynamic>> items, {int unread = 2}) => (r) {
  if (r.path == '/alerts/unread-count') return FakeReply(200, {'count': unread});
  if (r.path == '/alerts') return _page(items);
  if (r.path == '/alerts/read-all') return FakeReply(200, {'updated': unread});
  if (r.method == 'PUT') return FakeReply(200, {});
  return FakeReply(404);
};

void main() {
  for (final width in [320.0, 390.0]) {
    group('largura ${width.toInt()}', () {
      testWidgets('sino: alvo de 44 px, número e texto para o leitor de tela', (tester) async {
        await _pump(tester, handler: _server([]), width: width, bell: true);
        final size = tester.getSize(find.byType(InkWell).first);
        expect(size.width, greaterThanOrEqualTo(44));
        expect(size.height, greaterThanOrEqualTo(44));
        expect(find.text('2'), findsOneWidget);
        expect(find.bySemanticsLabel('Alertas, 2 não lidos'), findsOneWidget);
      });

      testWidgets('sino sem alerta não lido: o rótulo é só "Alertas"', (tester) async {
        await _pump(tester, handler: _server([], unread: 0), width: width, bell: true);
        expect(find.bySemanticsLabel('Alertas'), findsOneWidget);
      });

      testWidgets('sino com 1 não lido: singular', (tester) async {
        await _pump(tester, handler: _server([], unread: 1), width: width, bell: true);
        expect(find.bySemanticsLabel('Alertas, 1 não lido'), findsOneWidget);
      });

      testWidgets('sino: a partir de 10 não lidos mostra 9+', (tester) async {
        await _pump(tester, handler: _server([], unread: 12), width: width, bell: true);
        expect(find.text('9+'), findsOneWidget);
      });

      testWidgets('lista os alertas, nada quebra no meio da palavra', (tester) async {
        await _pump(
          tester,
          handler: _server([
            json(id: 1, fieldName: 'Talhão da Várzea Baixa junto ao Córrego Água Fria, lado esquerdo'),
            json(id: 2, type: 'WEATHER_RISK', severity: 'MEDIUM', daysLate: null, read: true),
          ]),
          width: width,
        );
        expect(find.textContaining('Operação atrasada, Talhão da Várzea'), findsOneWidget);
        expect(find.text('Marcar todos como lidos'), findsOneWidget);
        expect(find.text('Mostrando 1–2 de 2'), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(brokenWords(tester), isEmpty);
      });

      testWidgets('3 do mesmo tipo viram um grupo que abre', (tester) async {
        await _pump(
          tester,
          handler: _server([json(id: 1, fieldName: 'A'), json(id: 2, fieldName: 'B'), json(id: 3, fieldName: 'C')]),
          width: width,
        );
        expect(find.text('3 operações atrasadas'), findsOneWidget);
        expect(find.text('A, B e mais 1'), findsOneWidget);
        await tester.tap(find.text('3 operações atrasadas'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.textContaining('Operação atrasada, C'), findsOneWidget);
      });
    });
  }

  testWidgets('tocar num alerta marca como lido e abre o talhão', (tester) async {
    final env = await _pump(tester, handler: _server([json(id: 1), json(id: 2, type: 'WEATHER_RISK', daysLate: null)]));
    await tester.tap(find.textContaining('Operação atrasada, Talhão 01'));
    await _io(tester);
    expect(env.opened, [3]);
    expect(env.backend.requests.any((r) => r.method == 'PUT' && r.path == '/alerts/1/read'), isTrue);
    expect(find.textContaining('Não lido, Operação atrasada'), findsNothing);
  });

  testWidgets('Marcar todos como lidos chama o servidor e diz quantos', (tester) async {
    final env = await _pump(tester, handler: _server([json(id: 1)]));
    await tester.tap(find.text('Marcar todos como lidos'));
    await _io(tester);
    expect(env.backend.requests.any((r) => r.path == '/alerts/read-all'), isTrue);
    expect(env.controller.unread, 0);
  });

  testWidgets('sem alertas: estado vazio com o texto do web', (tester) async {
    await _pump(tester, handler: _server([], unread: 0));
    expect(find.text('Nenhum alerta'), findsOneWidget);
    expect(find.byIcon(LucideIcons.bellOff), findsOneWidget);
    expect(find.text('Marcar todos como lidos'), findsNothing);
  });

  testWidgets('sem sinal: "Sem conexão" escrito e Tentar de novo', (tester) async {
    await _pump(tester, handler: (r) => r.path == '/alerts' || r.path == '/alerts/unread-count' ? throw StateError('x') : FakeReply(404));
    expect(find.text('Sem conexão'), findsOneWidget);
    expect(find.text('Tentar de novo'), findsOneWidget);
  });

  testWidgets('erro do servidor mostra a mensagem dele, não o texto cru', (tester) async {
    await _pump(tester, handler: (r) => r.path == '/alerts' ? FakeReply(500, {'message': 'Falha interna'}) : FakeReply(200, {'count': 0}));
    expect(find.text('Falha interna'), findsOneWidget);
  });
}
