import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show BooleanExpressionOperators, Value;
import 'package:safralogic_mobile/core/db/app_database.dart';
import 'package:safralogic_mobile/core/sync/engine/sync_entities.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/app_scope.dart';
import 'package:safralogic_mobile/core/api/api_client.dart';
import 'package:safralogic_mobile/core/auth/auth_controller.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/agenda/agenda_controller.dart';
import 'package:safralogic_mobile/features/agenda/agenda_repository.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';
import 'package:safralogic_mobile/features/soil/review/review_repository.dart';
import 'package:safralogic_mobile/features/visit/visit_queue.dart';
import 'package:safralogic_mobile/features/soil/soil_files.dart';
import 'package:safralogic_mobile/features/soil/soil_repository.dart';

import 'local_support.dart';
import 'onda4_support.dart';

/// Banco em memória, pasta de arquivos temporária e um servidor falso: o que as
/// telas de laudo e de calculadora precisam para rodar sem sinal e subir de verdade.
class Laudos {
  Laudos._(this.local, this.backend, this.dio, this.dir, this.files);

  /// [handler] responde ao motor de envio; sem ele, o servidor está fora do ar.
  static Future<Laudos> open({SpyHandler? handler}) async {
    final backend = SpyBackend(handler ?? (_) => throw StateError('offline'));
    final dio = dioOn(backend);
    final dir = Directory.systemTemp.createTempSync('laudos');
    final laudos = Laudos._(TestLocal(dio: dio), backend, dio, dir, SoilFiles(() async => dir));
    // Talhão 3 da Fazenda 1 (GO), onde estão os laudos dos testes.
    await laudos.local.seed('producers', {'id': 1, 'name': 'Produtor'});
    await laudos.local.seed('farms', {'id': 1, 'producerId': 1, 'name': 'Fazenda Boa Vista', 'state': 'GO'},
        parentEntity: 'producers', parentId: 1);
    await laudos.local.seed(
      'fields',
      {'id': 3, 'farmId': 1, 'identification': 'Talhão 3', 'area': 40.0, 'currentCrop': 'Soja'},
      parentEntity: 'farms',
      parentId: 1,
    );
    return laudos;
  }

  final TestLocal local;
  final SpyBackend backend;
  final Dio dio;
  final Directory dir;
  final SoilFiles files;

  SoilRepository get soil => SoilRepository(local: local.data, dio: dio, files: files);
  SoilReviewRepository get review => SoilReviewRepository(local: local.data);

  /// Como [TestLocal.seed], mas com as colunas de ordem e de dia que a descida do
  /// servidor preenche: sem elas a lista não teria a ordem que a tela promete.
  Future<void> seed(String entity, Map<String, dynamic> json, {String? parentEntity, int? parentId}) async {
    await local.seed(entity, json, parentEntity: parentEntity, parentId: parentId);
    final columns = RecordColumns(syncEntityOf(entity), json);
    final db = local.db;
    await (db.update(db.localRecords)..where((r) => r.entity.equals(entity) & r.serverId.equals(json['id'] as int))).write(
      LocalRecordsCompanion(
        day: Value(columns.day),
        sortKey: Value(columns.sortKey),
        searchText: Value(columns.searchText),
      ),
    );
  }

  Future<void> seedAnalysis({int id = 5, String status = 'EXTRACTED', String name = 'laudo-lab.pdf'}) =>
      seed(
        'soil-analyses',
        analysisJsonOf(id: id, status: status, name: name),
        parentEntity: 'fields',
        parentId: 3,
      );

  Future<void> seedLayer(Map<String, Object?> layer, {int analysisId = 5}) => seed(
    'soil-analysis-layers',
    {...layer, 'analysisId': analysisId},
    parentEntity: 'soil-analyses',
    parentId: analysisId,
  );

  /// Espera o motor de envio (que roda sem ser esperado) terminar a rodada.
  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 80));

  Future<void> close() async {
    await local.close();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  }
}

Map<String, Object?> analysisJsonOf({int id = 5, String status = 'EXTRACTED', String name = 'laudo-lab.pdf'}) => {
  'id': id,
  'fieldId': 3,
  'fileName': name,
  'objectKey': 'analises-solo/3/$id.pdf',
  'extractionStatus': status,
  'labName': 'Lab Solo Vivo',
  'reviewedAt': null,
  'createdAt': '2026-10-20T10:00:00',
};

/// Um PDF mínimo: só a assinatura e enchimento.
Uint8List pdfBytes({int size = 100}) => Uint8List(size)..setAll(0, [0x25, 0x50, 0x44, 0x46]);

/// Camada de 0 a 20 cm, com Ca impresso em mmolc/dm³.
Map<String, Object?> layerOf({int id = 10, int rowIndex = 0, int from = 0, int to = 20}) => {
  'id': id,
  'rowIndex': rowIndex,
  'depthFromCm': from,
  'depthToCm': to,
  'calcium': 2.5,
  'magnesium': 1.2,
  'potassium': 0.2992,
  'aluminum': 0.4,
  'potentialAcidity': 6.0,
  'clayPercent': 35.0,
  'phWater': 5.4,
  'organicMatter': 28.0,
  'organicMatterUnit': 'G_DM3',
  'phosphorus': 12.0,
  'phosphorusMethod': 'MEHLICH_1',
  'potassiumMethod': 'MEHLICH_1',
  'consistencyStatus': 'OK',
  'indexChecks': <Object?>[],
  'outOfRangeValues': <Object?>[],
  'editedFields': <Object?>[],
  'readings': [
    {'field': 'CALCIUM', 'value': 25, 'unit': 'MMOLC_DM3'},
  ],
};

/// Deixa o banco e os arquivos (que correm em tempo real) e a tela se acertarem.
/// Cada salto de arquivo ou de banco só avança quando a tela é redesenhada, então
/// alterna espera real e quadro até o texto da tela ficar parado por alguns quadros.
Future<void> settleDb(WidgetTester tester, {int maxRounds = 200}) async {
  String snapshot() => tester.widgetList<Text>(find.byType(Text)).map((t) => t.data ?? t.textSpan?.toPlainText()).join('|');
  var last = '';
  var steady = 0;
  bool busy() => find.text('Aguarde…').evaluate().isNotEmpty || find.text('Calculando...').evaluate().isNotEmpty ||
      find.text('Baixando o PDF…').evaluate().isNotEmpty;
  for (var i = 0; i < maxRounds && (steady < 6 || busy()); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 8)));
    await tester.pump(const Duration(milliseconds: 20));
    final now = snapshot();
    steady = now == last ? steady + 1 : 0;
    last = now;
  }
  // Esqueleto animado nunca "assenta": poucos quadros bastam para a rota terminar de entrar.
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _FakeAuth extends Fake implements AuthController {}

class _FakeApi extends Fake implements ApiClient {
  _FakeApi(this.dio);
  @override
  final Dio dio;
}

class _FakeSettings extends Fake implements AppSettings {}

class _FakeQueue extends Fake implements VisitQueue {}

/// Agenda que conhece só o talhão 3 (Soja, 40 ha) da Fazenda Boa Vista (GO).
class FakeAgendaOfLaudos extends AgendaController {
  FakeAgendaOfLaudos() : super(AgendaRepository());

  @override
  Field? field(int id) =>
      const Field(id: 3, farmId: 1, identification: 'Talhão 3', area: 40, currentCrop: 'Soja');

  @override
  Farm? farm(int id) => const Farm(id: 1, name: 'Fazenda Boa Vista', state: 'GO');
}

/// Sobe a [home] dentro do escopo do app, com o banco e a rede falsa de [laudos].
Future<void> pumpWithLaudos(
  WidgetTester tester,
  Laudos laudos,
  Widget home, {
  double width = 390,
  double height = 6000,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AppScope(
      local: laudos.local.data,
      auth: _FakeAuth(),
      api: _FakeApi(laudos.dio),
      agenda: FakeAgendaOfLaudos(),
      visits: _FakeQueue(),
      settings: _FakeSettings(),
      child: MaterialApp(theme: AppTheme.light(), home: home),
    ),
  );
  await settleDb(tester);
}
