import 'dart:io';

import '../../app_scope.dart';
import '../../core/db/app_database.dart';
import '../../core/sync/engine/local_data.dart';
import '../../core/sync/engine/record_store.dart';
import '../../core/sync/pending_sends.dart';
import '../../core/uuid.dart';
import '../agenda/models.dart';

/// Visitas: tudo grava no aparelho e sobe depois, com ou sem sinal. A foto é um
/// pedido próprio, que sobe depois da visita e só então sai do aparelho.
class VisitRepository {
  VisitRepository(
    this._local,
    this._pending,
    this._accountDir, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// O repositório do app: banco e fila da conta aberta, fotos na pasta dela.
  factory VisitRepository.fromScope(AppScope scope) => VisitRepository(
    scope.local,
    scope.pending,
    () async => scope.folder?.current(),
  );

  final LocalData _local;
  final PendingSends _pending;

  /// Pasta da conta aberta: as fotos esperam envio dentro dela.
  final Future<Directory?> Function() _accountDir;
  final DateTime Function() _clock;

  /// Cria a visita. A hora de início é a do campo e a safra é a do talhão no
  /// aparelho, para a visita feita segunda e enviada quarta não cair na safra errada.
  /// [clientRequestId] nasce uma vez por formulário: reenviar não duplica.
  Future<Visit> create({
    required int fieldId,
    required String title,
    required DateTime date,
    required String clientRequestId,
    String? diagnostico,
    String? atividades,
    String? proximasEtapas,
    List<DiagnosticItem> items = const [],
    List<String> photoPaths = const [],
  }) async {
    final copies = await _copyPhotos(photoPaths);
    final Map<String, dynamic> saved;
    try {
      final cycleId = await _cycleFor(fieldId, date);
      final dateParam = _dateParam(date);
      saved = await _local.create(
        'visits',
        parentId: fieldId,
        data: {
          'fieldId': fieldId,
          'cycleId': ?cycleId,
          'title': title,
          'date': dateParam,
          'status': 'OPEN',
          'diagnostico': diagnostico,
          'atividades': atividades,
          'proximasEtapas': proximasEtapas,
          'fotos': <String>[],
          'diagnosticItems': [for (final i in items) i.toJson()],
        },
        request: SyncRequest(
          method: 'POST',
          path: '/fields/${await _local.refOf('fields', fieldId)}/visits',
          body: {
            'clientRequestId': clientRequestId,
            'title': title,
            'date': dateParam,
            if (_has(diagnostico)) 'diagnostico': diagnostico,
            if (_has(atividades)) 'atividades': atividades,
            if (_has(proximasEtapas)) 'proximasEtapas': proximasEtapas,
            if (items.isNotEmpty) 'diagnosticItems': await _itemsBody(items),
            if (cycleId != null) 'cycleId': await _local.refOf('cycles', cycleId),
            'startedAt': _clock().toUtc().toIso8601String(),
          },
        ),
      );
    } catch (_) {
      await _deleteAll(copies);
      rethrow;
    }
    await _enqueuePhotos(saved['id'] as int, copies);
    return Visit.fromJson(saved);
  }

  /// `PUT /visits/{id}`: o objeto inteiro. O backend exige título, diagnóstico,
  /// atividades e próximas etapas preenchidos, e só aceita visita em aberto.
  /// [keptPhotoKeys] são as fotos que ficam; o servidor apaga as ausentes, então a
  /// lista só vai no pedido quando a pessoa tirou alguma. As fotos novas sobem
  /// depois do `PUT`, uma a uma.
  Future<void> update(
    int id, {
    required String title,
    required String diagnostico,
    required String atividades,
    required String proximasEtapas,
    required List<DiagnosticItem> items,
    required List<String> keptPhotoKeys,
    List<String> newPhotoPaths = const [],
  }) async {
    final current = await _require(id);
    final currentKeys = List<String>.from(current['fotos'] as List? ?? const []);
    final removedAny = currentKeys.any((k) => !keptPhotoKeys.contains(k));
    final copies = await _copyPhotos(newPhotoPaths);
    try {
      await _local.update(
        'visits',
        id,
        data: {
          ...current,
          'title': title,
          'diagnostico': diagnostico,
          'atividades': atividades,
          'proximasEtapas': proximasEtapas,
          'diagnosticItems': [for (final i in items) i.toJson()],
          'fotos': removedAny ? keptPhotoKeys : currentKeys,
        },
        request: SyncRequest(
          method: 'PUT',
          path: '/visits/${await _local.refOf('visits', id)}',
          body: {
            'title': title,
            'diagnostico': diagnostico,
            'atividades': atividades,
            'proximasEtapas': proximasEtapas,
            'diagnosticItems': await _itemsBody(items),
            if (removedAny) 'fotos': keptPhotoKeys,
          },
        ),
      );
    } catch (_) {
      await _deleteAll(copies);
      rethrow;
    }
    await _enqueuePhotos(id, copies);
  }

  /// `PUT /visits/{id}/finalize` é idempotente (200 também para visita já finalizada).
  /// Leva a hora do campo, para o fim da visita não ser a hora do envio.
  Future<void> finalize(int id) async {
    final current = await _require(id);
    await _local.update(
      'visits',
      id,
      kind: 'finalize',
      data: {...current, 'status': 'FINALIZED'},
      request: SyncRequest(
        method: 'PUT',
        path: '/visits/${await _local.refOf('visits', id)}/finalize',
        body: {'finishedAt': _clock().toUtc().toIso8601String()},
      ),
    );
  }

  /// Visita que nunca subiu some sem chamar o servidor, e as fotos dela também.
  Future<void> delete(int id) async {
    await _pending.dropPhotos('visits', id);
    await _local.delete(
      'visits',
      id,
      request: SyncRequest(
        method: 'DELETE',
        path: '/visits/${await _local.refOf('visits', id)}',
      ),
    );
  }

  Future<Map<String, dynamic>> _require(int id) async {
    final current = await _local.byId('visits', id);
    if (current == null) throw StateError('Visita $id não está no aparelho.');
    return current;
  }

  /// A safra do talhão no dia da visita: a que cobre a data, com preferência pela
  /// ativa. Sem nenhuma, vale a ativa do servidor (a visita sobe sem `cycleId`).
  Future<int?> _cycleFor(int fieldId, DateTime date) async {
    final cycles = await _local.all('cycles', parentId: fieldId, parentPath: 'fields');
    final day = DateTime(date.year, date.month, date.day);
    final covering = cycles.where((c) {
      final start = DateTime.tryParse('${c['startDate']}');
      final end = c['endDate'] is String ? DateTime.tryParse(c['endDate'] as String) : null;
      return start != null && !day.isBefore(start) && (end == null || !day.isAfter(end));
    }).toList();
    if (covering.isEmpty) return null;
    final chosen = covering.where((c) => c['status'] == 'ACTIVE').firstOrNull ?? covering.first;
    return chosen['id'] as int?;
  }

  /// O item diagnóstico vai com o id da biblioteca (vale mais que o nome no servidor)
  /// quando o item está no aparelho; id temporário vira referência que o motor troca.
  Future<List<Map<String, dynamic>>> _itemsBody(List<DiagnosticItem> items) async {
    final body = <Map<String, dynamic>>[];
    for (final i in items) {
      final ref = i.libraryItemId == null ? null : await _libraryRef(i.libraryItemId!);
      body.add({'name': i.name, 'nivel': i.nivel, 'libraryItemId': ?ref});
    }
    return body;
  }

  Future<Object?> _libraryRef(int id) async {
    try {
      return await _local.refOf('library', id);
    } on StateError {
      return null;
    }
  }

  /// As fotos vêm do seletor de imagens, que as deixa num cache temporário: antes de
  /// qualquer coisa vão para a pasta da conta, de onde o motor as envia e apaga.
  Future<List<String>> _copyPhotos(List<String> sources) async {
    if (sources.isEmpty) return const [];
    final account = await _accountDir();
    if (account == null) throw StateError('Nenhuma conta aberta para guardar as fotos.');
    final dir = Directory('${account.path}/visitas');
    await dir.create(recursive: true);
    final copies = <String>[];
    try {
      for (final source in sources) {
        final ext = source.split('.').last.toLowerCase();
        final target = '${dir.path}/${newUuid()}.${ext.length <= 4 ? ext : 'jpg'}';
        await File(source).copy(target);
        copies.add(target);
      }
    } catch (_) {
      await _deleteAll(copies);
      rethrow;
    }
    return copies;
  }

  Future<void> _enqueuePhotos(int visitId, List<String> files) async {
    for (final file in files) {
      await _local.enqueue(
        'visits',
        visitId,
        kind: OutboxKinds.photo,
        request: SyncRequest(
          method: 'POST',
          path: '/visits/${await _local.refOf('visits', visitId)}/photos',
          body: {'clientPhotoId': newUuid()},
          filePath: file,
          deleteFileAfterSend: true,
        ),
      );
    }
  }

  Future<void> _deleteAll(List<String> paths) async {
    for (final path in paths) {
      try {
        await File(path).delete();
      } on FileSystemException {
        // já não existe
      }
    }
  }

  static bool _has(String? s) => s != null && s.trim().isNotEmpty;

  static String _dateParam(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
