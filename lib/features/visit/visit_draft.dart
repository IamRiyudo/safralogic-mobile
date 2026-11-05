import 'package:flutter/foundation.dart';

import '../../core/storage/json_store.dart';
import '../agenda/models.dart';

/// O que a pessoa digitou no formulário de visita e ainda não salvou. As fotos
/// não entram: o seletor as deixa num cache que o sistema pode limpar.
class VisitDraft {
  const VisitDraft({
    required this.title,
    required this.diagnostico,
    required this.atividades,
    required this.proximasEtapas,
    required this.date,
    required this.items,
  });

  final String title;
  final String diagnostico;
  final String atividades;
  final String proximasEtapas;
  final DateTime date;
  final List<DiagnosticItem> items;

  Map<String, dynamic> toJson() => {
    'title': title,
    'diagnostico': diagnostico,
    'atividades': atividades,
    'proximasEtapas': proximasEtapas,
    'date': date.toIso8601String().substring(0, 10),
    'items': [for (final i in items) i.toJson()],
  };

  static VisitDraft? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    String text(String key) => json[key] is String ? json[key] as String : '';
    return VisitDraft(
      title: text('title'),
      diagnostico: text('diagnostico'),
      atividades: text('atividades'),
      proximasEtapas: text('proximasEtapas'),
      date: DateTime.tryParse(text('date')) ?? DateTime.now(),
      items: [
        for (final i
            in (json['items'] as List? ?? const [])
                .whereType<Map<String, dynamic>>())
          DiagnosticItem.fromJson(i),
      ],
    );
  }
}

/// Rascunhos de visita na pasta da conta: um por talhão (visita nova) e um por
/// visita (edição). Falha ao gravar nunca atrapalha quem digita.
class VisitDraftStore {
  VisitDraftStore(this._store);

  final JsonStore _store;

  static String _name(int fieldId, int? visitId) => visitId == null
      ? 'rascunho_visita_talhao_$fieldId'
      : 'rascunho_visita_$visitId';

  Future<VisitDraft?> read(int fieldId, {int? visitId}) async {
    try {
      return VisitDraft.fromJson(await _store.read(_name(fieldId, visitId)));
    } on Object catch (e) {
      debugPrint('Rascunho de visita ilegível: ${e.runtimeType}');
      return null;
    }
  }

  Future<void> write(int fieldId, VisitDraft draft, {int? visitId}) async {
    try {
      await _store.write(_name(fieldId, visitId), draft.toJson());
    } on Object catch (e) {
      debugPrint('Rascunho de visita não gravado: ${e.runtimeType}');
    }
  }

  Future<void> clear(int fieldId, {int? visitId}) async {
    try {
      await _store.delete(_name(fieldId, visitId));
    } on Object catch (e) {
      debugPrint('Rascunho de visita não apagado: ${e.runtimeType}');
    }
  }
}
