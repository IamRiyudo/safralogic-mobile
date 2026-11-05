import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/api/api_client.dart';
import '../../core/storage/json_store.dart';
import '../agenda/models.dart';
import 'pending_visit.dart';

/// Fila de visitas feitas no aparelho, à espera de envio.
///
/// Toda visita entra primeiro aqui (com ou sem sinal) e sobe sozinha quando a
/// conexão existe: logo depois de salvar, a cada 30 segundos enquanto houver
/// pendências e quando o agrônomo puxa a tela para atualizar.
class VisitQueue extends ChangeNotifier {
  VisitQueue({
    required this._dio,
    JsonStore? store,
    Future<Directory> Function()? baseDir,
    this.onSent,
  }) : _store = store ?? JsonStore(),
       _baseDir = baseDir ?? getApplicationDocumentsDirectory;

  final Dio _dio;
  final JsonStore _store;
  final Future<Directory> Function() _baseDir;

  /// Chamado quando ao menos uma visita terminou de subir (para atualizar a agenda).
  final Future<void> Function()? onSent;

  static const _file = 'fila_visitas';

  final List<PendingVisit> _items = [];
  bool _syncing = false;
  bool _offline = false;
  Timer? _timer;

  List<PendingVisit> get items => List.unmodifiable(_items);
  bool get syncing => _syncing;
  bool get offline => _offline;
  bool get isEmpty => _items.isEmpty;

  List<PendingVisit> of(int fieldId) =>
      _items.where((v) => v.fieldId == fieldId).toList();

  Future<void> start() async {
    final json = await _store.read(_file);
    final raw = (json as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    _items
      ..clear()
      ..addAll(raw.map(PendingVisit.fromJson));
    // Visita antiga ganha a chave ao carregar; grava para o id não mudar no próximo ciclo.
    if (raw.any((m) => m['clientRequestId'] == null)) await _persist();
    notifyListeners();
    _timer ??= Timer.periodic(const Duration(seconds: 30), (_) {
      if (_items.isNotEmpty) sync();
    });
    await sync();
  }

  bool isPending(String localId) => _items.any((v) => v.localId == localId);

  /// Guarda a visita no aparelho e tenta enviar na hora. Devolve o
  /// identificador local, para quem chamou saber se ela já subiu.
  ///
  /// As fotos vêm do seletor de imagens, que as deixa num cache temporário;
  /// por isso são copiadas para a pasta do app antes de qualquer coisa.
  Future<String> add({
    required int fieldId,
    required String title,
    required DateTime date,
    String? diagnostico,
    String? atividades,
    String? proximasEtapas,
    List<String> photoPaths = const [],
    List<DiagnosticItem> diagnosticItems = const [],
  }) async {
    final localId = PendingVisit.newLocalId();
    final dir = Directory('${(await _baseDir()).path}/visitas');
    await dir.create(recursive: true);

    final saved = <String>[];
    for (var i = 0; i < photoPaths.length; i++) {
      final ext = photoPaths[i].split('.').last.toLowerCase();
      final target =
          '${dir.path}/${localId}_$i.${ext.length <= 4 ? ext : 'jpg'}';
      await File(photoPaths[i]).copy(target);
      saved.add(target);
    }

    _items.add(
      PendingVisit(
        localId: localId,
        fieldId: fieldId,
        title: title,
        date: date,
        createdAt: DateTime.now(),
        diagnostico: diagnostico,
        atividades: atividades,
        proximasEtapas: proximasEtapas,
        photos: saved,
        diagnosticItems: diagnosticItems,
      ),
    );
    await _persist();
    notifyListeners();
    unawaited(sync());
    return localId;
  }

  Future<void> sync() async {
    if (_syncing || _items.isEmpty) return;
    _syncing = true;
    notifyListeners();

    var sentAny = false;
    try {
      for (final item in List.of(_items)) {
        if (item.blocked) continue;
        try {
          await _send(item);
          _items.remove(item);
          await _persist();
          await _deletePhotos(item);
          sentAny = true;
          _offline = false;
        } on DioException catch (e) {
          if (isNetworkError(e)) {
            _offline = true;
            break; // sem sinal: tenta tudo de novo mais tarde
          }
          final status = e.response?.statusCode;
          if (status == 409) {
            // Chave já usada em outro talhão ou em visita excluída: repetir não adianta.
            // A visita fica na lista, parada, para a pessoa decidir (nada se perde).
            item
              ..idConflict = true
              ..blocked = true
              ..lastError =
                  'Este envio já foi usado por outra visita. '
                  'Toque para tentar de novo com um novo envio ou descartar.';
          } else {
            item.lastError = _message(e);
            if (_isPermanentRejection(status)) item.blocked = true;
          }
          await _persist();
        }
        notifyListeners();
      }
    } finally {
      _syncing = false;
      notifyListeners();
    }

    if (sentAny) await onSent?.call();
  }

  Future<void> _send(PendingVisit item) async {
    if (!item.created) {
      // Uma tentativa anterior pode ter criado a visita sem a resposta chegar.
      // Antes de criar de novo, procura a mesma visita no servidor.
      if (item.legacyLookupPending) {
        item.serverId = await _findExisting(item);
        item.legacyLookupPending = false;
      }
      if (!item.created) {
        item.createAttempted = true;
        await _persist();
        final response = await _dio.post<Map<String, dynamic>>(
          '/fields/${item.fieldId}/visits',
          data: item.toCreateRequest(),
        );
        item.serverId = response.data!['id'] as int;
      }
      item.lastError = null;
      await _persist();
      notifyListeners();
    }

    if (item.photosLeft > 0) {
      // Mesma ideia para as fotos: confere quantas o servidor já tem.
      final visit = await _dio.get<Map<String, dynamic>>(
        '/visits/${item.serverId}',
      );
      item.uploadedPhotos = _photoCount(visit.data) > item.uploadedPhotos
          ? _photoCount(visit.data).clamp(0, item.photos.length)
          : item.uploadedPhotos;

      while (item.photosLeft > 0) {
        final path = item.photos[item.uploadedPhotos];
        final response = await _dio.post<Map<String, dynamic>>(
          '/visits/${item.serverId}/photos',
          data: FormData.fromMap({
            'file': await MultipartFile.fromFile(
              path,
              filename: path.split('/').last,
            ),
          }),
        );
        item.uploadedPhotos = _photoCount(response.data)
            .clamp(item.uploadedPhotos + 1, item.photos.length);
        await _persist();
        notifyListeners();
      }
    }
  }

  /// Só para visita guardada antes da chave existir. Com `clientRequestId`, o
  /// reenvio do POST já devolve a visita criada (200), sem procurar.
  Future<int?> _findExisting(PendingVisit item) async {
    final response = await _dio.get<dynamic>(
      '/fields/${item.fieldId}/visits',
      queryParameters: {'size': 50, 'sort': 'date,desc'},
    );
    final data = response.data;
    final content = data is Map<String, dynamic>
        ? data['content'] as List?
        : data as List?;
    for (final v in (content ?? const []).whereType<Map<String, dynamic>>()) {
      if (v['title'] == item.title &&
          v['date'] == item.dateParam &&
          (v['diagnostico'] ?? '') == (item.diagnostico ?? '') &&
          (v['atividades'] ?? '') == (item.atividades ?? '')) {
        return v['id'] as int;
      }
    }
    return null;
  }

  /// Recusa que repetir não resolve (400, 403, 404, 409, 413, 415, 422...).
  /// 401 (sessão), 408 e 429 (tente depois) e 5xx continuam sendo repetidos.
  static bool _isPermanentRejection(int? status) =>
      status != null &&
      status >= 400 &&
      status < 500 &&
      status != 401 &&
      status != 408 &&
      status != 429;

  static int _photoCount(Map<String, dynamic>? visit) =>
      visit?['fotos'] is List ? (visit!['fotos'] as List).length : 0;

  static String _message(DioException e) {
    final data = e.response?.data;
    if (data is Map) {
      final messages = data['messages'];
      final first = messages is List && messages.isNotEmpty
          ? messages.first
          : null;
      final msg = first ?? data['message'] ?? data['detail'] ?? data['error'];
      if (msg != null) return '$msg';
    }
    return 'O servidor recusou o envio (erro ${e.response?.statusCode ?? '-'}).';
  }

  Future<void> _deletePhotos(PendingVisit item) async {
    for (final path in item.photos) {
      try {
        await File(path).delete();
      } on FileSystemException {
        // já não existe
      }
    }
  }

  Future<void> _persist() =>
      _store.write(_file, _items.map((v) => v.toJson()).toList());

  /// Tenta de novo uma visita que o servidor recusou.
  Future<void> retry(String localId) async {
    for (final v in _items.where((v) => v.localId == localId)) {
      v.lastError = null;
      v.blocked = false;
      if (v.idConflict) {
        v.clientRequestId = PendingVisit.newClientRequestId();
        v.idConflict = false;
      }
    }
    await _persist();
    notifyListeners();
    await sync();
  }

  /// Descarta uma visita da fila (e as fotos guardadas dela).
  Future<void> discard(String localId) async {
    final item = _items.where((v) => v.localId == localId).firstOrNull;
    if (item == null) return;
    _items.remove(item);
    await _persist();
    await _deletePhotos(item);
    notifyListeners();
  }

  /// Ao sair da conta. As fotos ainda não enviadas são apagadas junto.
  Future<void> clear() async {
    for (final item in _items) {
      await _deletePhotos(item);
    }
    _items.clear();
    await _store.delete(_file);
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
