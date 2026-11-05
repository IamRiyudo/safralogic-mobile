import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme/app_colors.dart';
import '../agenda/models.dart';

/// Situação das operações de um talhão, com a mesma regra do web
/// (`situacao.ts`): a próxima, quando ela acontece e o que está atrasado.
/// Fonte única para a lista de talhões e para o resumo da ficha.
class FieldSituation {
  FieldSituation(Iterable<Operation> operations, {DateTime? now})
    : _today = dateOnly(now ?? DateTime.now()),
      total = operations.length,
      done = operations.where((o) => !o.pending).length,
      pending = operations.where((o) => o.pending).toList()..sort(_byDateTime);

  final DateTime _today;

  /// Todas as operações do talhão.
  final int total;

  /// Quantas já foram feitas.
  final int done;

  /// As que faltam, da mais cedo para a mais tarde (atrasadas primeiro).
  final List<Operation> pending;

  static int _byDateTime(Operation a, Operation b) {
    final byDate = a.date.compareTo(b.date);
    return byDate != 0 ? byDate : (a.time ?? '').compareTo(b.time ?? '');
  }

  /// Pendente com data passada.
  bool isOverdue(Operation o) => o.pending && dateOnly(o.date).isBefore(_today);

  int get overdue => pending.where(isOverdue).length;

  Operation? get next => pending.firstOrNull;

  /// "Hoje, às 06:00", "Atrasada, era 01/10/2026" ou "20/11/2026, às 07:30".
  String when(Operation o) {
    final day = dateOnly(o.date);
    final hour = shortTime(o.time);
    if (day == _today) return hour == null ? 'Hoje' : 'Hoje, às $hour';
    if (day.isBefore(_today)) return 'Atrasada, era ${formatDate(o.date)}';
    return hour == null
        ? formatDate(o.date)
        : '${formatDate(o.date)}, às $hour';
  }

  /// Vermelho forte se atrasada, alerta se é hoje, cinza no resto: a cor só
  /// reforça o texto de [when].
  Color whenColor(Operation o) {
    final day = dateOnly(o.date);
    if (day.isBefore(_today)) return AppColors.erroForte;
    if (day == _today) return AppColors.alertaForte;
    return AppColors.textoSecundario;
  }

  /// "3 a fazer, 2 atrasadas" ou "Todas feitas".
  String get summary {
    if (pending.isEmpty) return 'Todas feitas';
    final todo = '${pending.length} a fazer';
    final late = overdue;
    if (late == 0) return todo;
    return '$todo, $late ${late == 1 ? 'atrasada' : 'atrasadas'}';
  }
}

/// "1 foto", "3 fotos".
String plural(int n, String one, String many) => '$n ${n == 1 ? one : many}';
