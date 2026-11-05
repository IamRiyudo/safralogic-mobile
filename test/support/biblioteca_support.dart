import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/auth/auth_user.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/engine/record_store.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_coordinator.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_entities.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';
import 'package:safralogic_mobile/features/visit/visit_queue.dart';

import 'local_support.dart';

/// Registro como se tivesse descido do servidor, com as colunas de busca e ordem
/// preenchidas (o `TestLocal.seed` deixa-as vazias).
Future<void> seedIndexed(
  TestLocal local,
  String entity,
  Map<String, dynamic> json, {
  String? parentEntity,
  int? parentId,
}) async {
  String? parent;
  if (parentEntity != null) {
    final row = await (local.db.select(local.db.localRecords)
          ..where((r) => r.entity.equals(parentEntity) & r.serverId.equals(parentId!)))
        .getSingle();
    parent = row.localId;
  }
  final columns = RecordColumns(syncEntityOf(entity), json);
  await local.db.into(local.db.localRecords).insert(
        LocalRecordsCompanion.insert(
          localId: newLocalId(),
          entity: entity,
          serverId: Value(json['id'] as int),
          parentLocalId: Value(parent),
          dataJson: jsonEncode(json),
          etag: Value('"${entity}_${json['id']}"'),
          day: Value(columns.day),
          sortKey: Value(columns.sortKey),
          searchText: Value(columns.searchText),
          updatedAt: DateTime(2026),
        ),
      );
}

class StubAuth extends Fake implements AuthController {
  StubAuth([this._user]);
  final AuthUser? _user;
  bool passwordChangedCalled = false;
  @override
  AuthUser? get user => _user;
  @override
  Future<void> passwordChanged() async => passwordChangedCalled = true;
}

class StubApi extends Fake implements ApiClient {
  StubApi(this.dio);
  @override
  final Dio dio;
}

class OfflineCoordinator extends SyncCoordinator {
  OfflineCoordinator() : super(() => throw UnimplementedError());
  @override
  SyncActivity get activity => SyncActivity.offline;
}

class StubAgenda extends Fake implements AgendaController {
  StubAgenda({this.farms = const [], this.fields = const []});
  final List<Farm> farms;
  final List<Field> fields;
  @override
  AgendaSnapshot? get snapshot => AgendaSnapshot(
        syncedAt: DateTime(2026, 11, 5),
        farms: farms,
        fields: fields,
        operations: const [],
        visits: const [],
      );
  @override
  Field? field(int id) => fields.where((f) => f.id == id).firstOrNull;
  @override
  Farm? farm(int id) => farms.where((f) => f.id == id).firstOrNull;
}

class StubVisits extends Fake implements VisitQueue {}

/// Monta [page] dentro do `AppScope` com o banco do aparelho em memória.
Future<StubAuth> pumpWithLocal(
  WidgetTester tester,
  Widget page,
  TestLocal local, {
  double width = 390,
  bool offline = false,
  AgendaController? agenda,
  AuthUser? user,
  Dio? dio,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = StubAuth(user);
  await tester.pumpWidget(
    AppScope(
      local: local.data,
      coordinator: offline ? OfflineCoordinator() : null,
      auth: auth,
      api: StubApi(dio ?? Dio()),
      agenda: agenda ?? StubAgenda(),
      visits: StubVisits(),
      settings: AppSettings(),
      child: MaterialApp(theme: AppTheme.light(), home: page),
    ),
  );
  await tester.pump();
  return auth;
}
