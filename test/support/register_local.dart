import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/engine/record_store.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_entities.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/farms/farms_repository.dart';
import 'package:safralogic_mobile/features/field/field_repository.dart';
import 'package:safralogic_mobile/features/cycles/cycles_repository.dart';
import 'package:safralogic_mobile/features/producers/producers_repository.dart';

import 'local_support.dart';

export 'register_backend.dart' show farmJson, producerJson;

Widget host(Widget child) => MaterialApp(theme: AppTheme.light(), home: child);

/// Os repositórios dos cadastros sobre o banco em memória do teste.
class Repos {
  Repos(this.local)
    : producers = ProducersRepository(local.data),
      farms = FarmsRepository(local.data),
      fields = FieldRepository(local.data),
      cycles = CyclesRepository(local.data, clock: () => DateTime(2026, 11, 5));

  final TestLocal local;
  final ProducersRepository producers;
  final FarmsRepository farms;
  final FieldRepository fields;
  final CyclesRepository cycles;
}

/// Registro como se tivesse descido do servidor, já com as colunas de busca e ordem.
Future<void> seedRow(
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
      day: Value(columns.day),
      sortKey: Value(columns.sortKey),
      searchText: Value(columns.searchText),
      dataJson: jsonEncode(json),
      etag: Value('"${entity}_${json['id']}"'),
      updatedAt: DateTime(2026),
    ),
  );
}

Map<String, Object?> fieldJson(int id, {int farmId = 1, String name = 'Talhão 12', String? crop = 'Soja'}) => {
  'id': id,
  'farmId': farmId,
  'identification': name,
  'area': 150.5,
  'currentCrop': crop,
  'soilType': 'Argiloso',
};

Map<String, Object?> cycleJson(int id, String status, {int fieldId = 3, String? end}) => {
  'id': id,
  'fieldId': fieldId,
  'name': 'Safra Soja ${2020 + id}',
  'culture': 'Soja',
  'startDate': '2025-10-01',
  'endDate': end,
  'status': status,
};

/// Corpo do pedido guardado na fila.
Map<String, dynamic> bodyOf(OutboxEntry entry) =>
    (jsonDecode(entry.payloadJson) as Map<String, dynamic>)['body'] as Map<String, dynamic>? ?? {};

String pathOf(OutboxEntry entry) => (jsonDecode(entry.payloadJson) as Map<String, dynamic>)['path'] as String;

String methodOf(OutboxEntry entry) => (jsonDecode(entry.payloadJson) as Map<String, dynamic>)['method'] as String;
