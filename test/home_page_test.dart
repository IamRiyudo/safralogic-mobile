import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/format.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/agenda/agenda_widgets.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/home/home_page.dart';
import 'package:safralogic_mobile/features/home/home_shell.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';
import 'package:safralogic_mobile/features/visit/visit_queue.dart';

import 'support/fake_backend.dart';
import 'support/text_fit.dart';

/// Agenda sem rede nem disco, com o retrato e o estado de sincronização à mão.
class _FakeAgenda extends AgendaController {
  _FakeAgenda(this._snap, this._state) : super(AgendaRepository(dio: Dio()));

  final AgendaSnapshot? _snap;
  final SyncState _state;

  @override
  AgendaSnapshot? get snapshot => _snap;
  @override
  SyncState get sync => _state;
  @override
  bool get hasData => _snap != null;
  @override
  Future<void> start() async {}
  @override
  Future<void> refresh() async {}

  List<Operation> _pending(bool Function(DateTime) test) =>
      (_snap?.operations ?? const <Operation>[])
          .where((o) => o.pending && test(dateOnly(o.date)))
          .toList();
  DateTime get _day => dateOnly(DateTime.now());

  @override
  List<Operation> get overdue => _pending((d) => d.isBefore(_day));
  @override
  List<Operation> get today => _pending((d) => d == _day);
  @override
  List<Operation> get upcoming => _pending(
    (d) => d.isAfter(_day) && d.isBefore(_day.add(const Duration(days: 8))),
  );
  @override
  List<Visit> get openVisits =>
      (_snap?.visits ?? const <Visit>[]).where((v) => v.open).toList();
  @override
  Field? field(int id) => _snap?.fields.where((f) => f.id == id).firstOrNull;
  @override
  Farm? farm(int id) => _snap?.farms.where((f) => f.id == id).firstOrNull;
}

class _FakeQueue extends VisitQueue {
  _FakeQueue() : super(dio: Dio());
  @override
  Future<void> start() async {}
}

Operation _op(
  int id,
  OperationType type,
  int daysFromToday, {
  String? time = '07:30:00',
  bool pending = true,
}) => Operation(
  id: id,
  fieldId: 1,
  type: type,
  pending: pending,
  date: dateOnly(DateTime.now()).add(Duration(days: daysFromToday)),
  time: time,
);

AgendaSnapshot _snapshot(
  List<Operation> ops, [
  List<Visit> visits = const [],
]) => AgendaSnapshot(
  syncedAt: DateTime(2026, 11, 5, 8, 0),
  farms: const [
    Farm(id: 1, name: 'Fazenda Santa Maria do Sul e Anexos Reunidos Ltda'),
  ],
  fields: const [
    Field(
      id: 1,
      farmId: 1,
      identification: 'Talhão Norte 14, gleba do córrego grande, divisa com a estrada velha',
    ),
  ],
  operations: ops,
  visits: visits,
);

Future<void> _pump(
  WidgetTester tester,
  AgendaController agenda, {
  double width = 360,
  Widget home = const HomePage(),
}) async {
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final service = buildAuthService(FakeBackend.offline());
  final auth = AuthController(service);
  final api = ApiClient(auth: service, onSessionExpired: auth.sessionExpired);
  final visits = _FakeQueue();
  addTearDown(visits.dispose);
  await tester.pumpWidget(
    AppScope(
      auth: auth,
      api: api,
      agenda: agenda,
      visits: visits,
      settings: AppSettings(),
      child: MaterialApp(theme: AppTheme.light(), home: home),
    ),
  );
  await tester.pump();
}

void main() {
  setUpAll(loadInter);

  for (final width in [320.0, 390.0]) {
    testWidgets('fonte grande (1,6x) em ${width.toInt()} px: nenhuma palavra quebra no meio', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(
        tester,
        _FakeAgenda(
          _snapshot([_op(1, OperationType.spraying, -2), _op(2, OperationType.planting, 0), _op(3, OperationType.liming, 3)]),
          SyncState.idle,
        ),
        width: width,
      );
      expect(tester.takeException(), isNull);
      expect(brokenWords(tester), isEmpty);
    });
  }

  testWidgets('pior caso: nomes longos, atraso, vários itens, sem estouro', (
    tester,
  ) async {
    final ops = [
      _op(1, OperationType.spraying, -12),
      _op(2, OperationType.planting, 0, time: null),
      for (var i = 0; i < 14; i++)
        _op(10 + i, OperationType.fertilizing, 1 + i % 5),
    ];
    for (final width in [320.0, 360.0, 430.0]) {
      await _pump(
        tester,
        _FakeAgenda(_snapshot(ops), SyncState.idle),
        width: width,
      );
      expect(tester.takeException(), isNull, reason: 'largura $width');
    }
    expect(find.text('Agendamento'), findsWidgets);
    expect(find.text('Atrasada há 12 dias'), findsOneWidget);
    expect(find.text('Hoje'), findsWidgets);
    expect(find.text('Para hoje'), findsOneWidget);
    expect(find.textContaining('Olá'), findsNothing);
    expect(find.textContaining(' · '), findsNothing);
  });

  testWidgets(
    'vazio de verdade: sem nenhuma operação mostra o aviso de vazio',
    (tester) async {
      await _pump(tester, _FakeAgenda(_snapshot(const []), SyncState.idle));
      expect(find.text('Nenhuma operação agendada'), findsOneWidget);
      expect(
        find.text('Nenhuma visita em aberto.', skipOffstage: false),
        findsOneWidget,
      );
    },
  );

  testWidgets('um item: dia sem nada pendente diz "Nada para hoje."', (
    tester,
  ) async {
    await _pump(
      tester,
      _FakeAgenda(_snapshot([_op(1, OperationType.liming, 3)]), SyncState.idle),
    );
    expect(find.text('Nada para hoje.'), findsOneWidget);
    expect(find.text('Calagem'), findsOneWidget);
    expect(
      find.text('Quinta, 5 de novembro'),
      findsNothing,
    ); // cabeçalho é do dia da operação
  });

  testWidgets('carregando: esqueleto e números em traço, sem spinner solto', (
    tester,
  ) async {
    await _pump(tester, _FakeAgenda(null, SyncState.syncing));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('–'), findsWidgets);
  });

  testWidgets('erro sem dados: alerta com "Tentar de novo" e sem resumo', (
    tester,
  ) async {
    await _pump(tester, _FakeAgenda(null, SyncState.error));
    expect(find.text('Não foi possível carregar a agenda.'), findsOneWidget);
    expect(find.text('Tentar de novo'), findsOneWidget);
    expect(find.text('Para hoje'), findsNothing);
  });

  testWidgets('sem sinal com dados salvos: avisa e mantém a lista', (
    tester,
  ) async {
    await _pump(
      tester,
      _FakeAgenda(
        _snapshot([_op(1, OperationType.planting, 0)]),
        SyncState.offline,
      ),
    );
    expect(
      find.textContaining('Sem sinal. Mostrando dados salvos'),
      findsOneWidget,
    );
    expect(find.text('Plantio'), findsOneWidget);
  });

  testWidgets('linhas de operação têm pelo menos 44 px de altura', (
    tester,
  ) async {
    await _pump(
      tester,
      _FakeAgenda(
        _snapshot([_op(1, OperationType.planting, 0)]),
        SyncState.idle,
      ),
    );
    expect(
      tester.getSize(find.byType(OperationRow)).height,
      greaterThanOrEqualTo(44),
    );
  });

  testWidgets(
    'barra inferior: cinco destinos, traço único e rótulo "Agendamento"',
    (tester) async {
      await _pump(
        tester,
        _FakeAgenda(_snapshot(const []), SyncState.idle),
        home: const HomeShell(),
      );
      final bar = find.byType(NavigationBar);
      Finder inBar(Finder f) => find.descendant(of: bar, matching: f);
      expect(inBar(find.byIcon(LucideIcons.calendarDays)), findsOneWidget);
      expect(inBar(find.byIcon(LucideIcons.landPlot)), findsOneWidget);
      expect(inBar(find.text('Agendamento')), findsOneWidget);
      expect(inBar(find.text('Talhões')), findsOneWidget);
      expect(inBar(find.text('Cadastros')), findsOneWidget);
      expect(inBar(find.text('Assistente')), findsOneWidget);
      expect(inBar(find.text('Mais')), findsOneWidget);
    },
  );


  test('datas por extenso e cabeçalho de dia', () {
    expect(
      fullDateLabel(DateTime(2026, 11, 5)),
      'Quinta-feira, 5 de novembro de 2026',
    );
    expect(
      fullDateLabel(DateTime(2026, 11, 8)),
      'Domingo, 8 de novembro de 2026',
    );
    expect(dayHeading(DateTime(2026, 10, 6)), 'Terça, 6 de outubro');
  });
}
