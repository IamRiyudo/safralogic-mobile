import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/auth/login_page.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';
import 'package:safralogic_mobile/features/visit/visit_queue.dart';

import 'fake_backend.dart';

/// Monta o login dentro do AppScope, como o main.dart, com backend falso.
Future<FakeBackend> pumpLogin(
  WidgetTester tester,
  FakeHandler handler, {
  double width = 390,
}) {
  return pumpWidgetInScope(
    tester,
    const LoginPage(),
    handler: handler,
    width: width,
  );
}

/// Monta uma tela dentro do AppScope, como o main.dart, com backend falso.
Future<FakeBackend> pumpWidgetInScope(
  WidgetTester tester,
  Widget page, {
  FakeHandler? handler,
  double width = 390,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final backend = FakeBackend(handler ?? (_) => FakeReply(200));
  final service = buildAuthService(backend);
  final auth = AuthController(service);
  final api = ApiClient(auth: service, onSessionExpired: auth.sessionExpired);
  final agenda = AgendaController(AgendaRepository(dio: api.dio));
  final visits = VisitQueue(dio: Dio());
  addTearDown(visits.dispose);

  await tester.pumpWidget(AppScope(
    auth: auth,
    api: api,
    agenda: agenda,
    visits: visits,
    settings: AppSettings(),
    child: MaterialApp(home: page),
  ));
  await tester.pump();
  return backend;
}

Finder field(String label) => find.widgetWithText(TextField, '');

