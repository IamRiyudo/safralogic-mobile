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
  String? get accountId => _user?.id;
  @override
  Future<void> passwordChanged() async => passwordChangedCalled = true;

  /// Passos do pedido de limpeza dos outros aparelhos, na ordem em que ocorreram.
  final ownWipe = <String>[];
  @override
  Future<void> beginOwnWipe() async => ownWipe.add('begin');
  @override
  Future<void> cancelOwnWipe() async => ownWipe.add('cancel');
  @override
  Future<void> ownWipeDone() async => ownWipe.add('done');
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
      settings: AppSettings(),
      child: MaterialApp(theme: AppTheme.light(), home: page),
    ),
  );
  await tester.pump();
  return auth;
}

/// Produtor, fazendas, talhões e safras do retrato de exemplo, no banco do aparelho.
Future<void> seedFarmTree(TestLocal local) async {
  await seedIndexed(local, 'producers', {
    'id': 9,
    'name': 'João Pereira',
    'whatsapp': '62999990000',
    'email': 'joao@exemplo.com',
  });
  for (final (id, name) in [(1, 'Fazenda Boa Vista'), (2, 'Fazenda Santa Maria')]) {
    await seedIndexed(local, 'farms', {'id': id, 'name': name, 'producerId': 9},
        parentEntity: 'producers', parentId: 9);
  }
  for (final (id, farmId, name) in [(3, 1, 'Talhão 1'), (4, 1, 'Talhão 2'), (5, 2, 'Talhão da Várzea')]) {
    await seedIndexed(local, 'fields', {'id': id, 'farmId': farmId, 'identification': name},
        parentEntity: 'farms', parentId: farmId);
  }
  await seedIndexed(
      local,
      'cycles',
      {'id': 11, 'fieldId': 3, 'name': 'Soja 2025/26', 'status': 'ACTIVE', 'startDate': '2025-09-01'},
      parentEntity: 'fields',
      parentId: 3);
  await seedIndexed(
      local,
      'cycles',
      {'id': 10, 'fieldId': 3, 'name': 'Milho 2025', 'status': 'COMPLETED', 'startDate': '2025-02-01'},
      parentEntity: 'fields',
      parentId: 3);
}

/// Espera o motor esvaziar a fila (ou parar o pedido recusado), até 3 s.
Future<void> settleOutbox(TestLocal local, {bool expectEmpty = true}) async {
  for (var i = 0; i < 60; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final entries = await local.outbox();
    if (expectEmpty ? entries.isEmpty : entries.any((e) => e.state != OutboxStates.pending)) return;
  }
}
