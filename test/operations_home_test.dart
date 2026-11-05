import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/format.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/home/home_page.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';
import 'package:safralogic_mobile/features/visit/visit_queue.dart';

import 'support/local_support.dart';
import 'support/fake_backend.dart';

class _FakeAuth extends Fake implements AuthController {}

class _FakeApi extends Fake implements ApiClient {
  _FakeApi(this.dio);
  @override
  final Dio dio;
}

class _Agenda extends AgendaController {
  _Agenda(this._snap) : super(AgendaRepository());
  final AgendaSnapshot _snap;
  @override
  AgendaSnapshot? get snapshot => _snap;
  @override
  bool get hasData => true;
  @override
  Future<void> start() async {}
  @override
  Future<void> refresh() async {}
  @override
  List<Operation> get overdue => const [];
  @override
  List<Operation> get today => const [];
  @override
  List<Operation> get upcoming => const [];
  @override
  List<Visit> get openVisits => const [];
  @override
  Field? field(int id) => _snap.fields.where((f) => f.id == id).firstOrNull;
  @override
  Farm? farm(int id) => _snap.farms.where((f) => f.id == id).firstOrNull;
}

class _Queue extends VisitQueue {
  _Queue() : super(dio: Dio());
  @override
  Future<void> start() async {}
}

void main() {
  final today = dateOnly(DateTime.now());
  // Sempre no mês de hoje, para o teste não depender da data de execução.
  final inThree = DateTime(today.year, today.month, today.day <= 25 ? today.day + 3 : today.day - 3);

  Future<void> open(WidgetTester tester, {List<Operation>? ops, double width = 360}) async {
    tester.view.physicalSize = Size(width, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final backend = FakeBackend((r) => FakeReply(200, {
      'availability': 'NO_FORECAST',
      'safe': false,
      'reason': 'Fora da janela de previsão.',
      'risks': [],
    }));
    final dio = Dio(BaseOptions(baseUrl: 'http://teste'))..httpClientAdapter = backend;
    final queue = _Queue();
    addTearDown(queue.dispose);
    final local = TestLocal(dio: dio);
    addTearDown(local.close);
    await tester.pumpWidget(
      AppScope(
        local: local.data,
        auth: _FakeAuth(),
        api: _FakeApi(dio),
        agenda: _Agenda(AgendaSnapshot(
          syncedAt: today,
          farms: const [Farm(id: 1, name: 'Fazenda Boa Vista')],
          fields: const [Field(id: 7, farmId: 1, identification: 'Talhão 7', area: 40)],
          operations: ops ??
              [
                Operation(id: 1, fieldId: 7, type: OperationType.spraying, pending: true, date: inThree, time: '07:30:00'),
                Operation(id: 2, fieldId: 7, type: OperationType.planting, pending: true, date: inThree, time: '09:00:00'),
              ],
          visits: const [],
        )),
        visits: queue,
        settings: AppSettings(),
        child: MaterialApp(theme: AppTheme.light(), home: const HomePage()),
      ),
    );
    await tester.pump();
  }

  testWidgets('Agendar operação fica visível na Agenda e abre o formulário vazio, sem FAB', (tester) async {
    await open(tester);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Esta semana'), findsOneWidget);
    await tester.tap(find.text('Agendar operação'));
    await tester.pumpAndSettle();
    expect(find.text('Tipo e talhão'), findsOneWidget);
    expect(find.text('Escolha a data'), findsOneWidget);
  });

  testWidgets('alternar para Mês mostra o calendário primeiro e uma ação só', (tester) async {
    await open(tester);
    await tester.tap(find.text('Mês'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Próximo mês'), findsOneWidget);
    expect(find.text('Agendar operação'), findsNothing);
    expect(find.text('Agendar neste dia'), findsOneWidget);
    expect(find.text('Para hoje'), findsNothing);
    expect(find.text('Esta semana'), findsNothing);
    await tester.tap(find.text('Agenda'));
    await tester.pumpAndSettle();
    expect(find.text('Esta semana'), findsOneWidget);
  });

  testWidgets('tocar num dia do mês e escolher Agendar neste dia abre o formulário com a data', (tester) async {
    await open(tester);
    await tester.tap(find.text('Mês'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel(RegExp('${inThree.day} de .*, 2 operações')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agendar neste dia'));
    await tester.pumpAndSettle();
    expect(find.text(formatDate(inThree)), findsWidgets);
    expect(find.text('Escolha a data'), findsNothing);
  });

  testWidgets('tocar num dia da faixa da semana abre o mês naquele dia', (tester) async {
    await open(tester, ops: const []);
    await tester.tap(find.text('${today.day}').first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Próximo mês'), findsOneWidget);
    expect(find.textContaining('Hoje,', findRichText: true), findsWidgets);
  });
}
