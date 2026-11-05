import 'dart:convert';

/// Resultado da junção do que foi editado com o que mudou no servidor.
class MergeResult {
  const MergeResult(this.merged, this.conflicts);

  final Map<String, dynamic> merged;

  /// Campos mudados dos dois lados, com valores diferentes.
  final Set<String> conflicts;

  bool get clean => conflicts.isEmpty;
}

/// Junção em 3 vias, olhando só os campos que a pessoa enviou. Campo que só um
/// lado mudou se junta sozinho; mudado dos dois lados com valores diferentes vira
/// conflito, e nesse caso `merged` guarda o valor local, para nada se perder.
MergeResult threeWayMerge({
  required Map<String, dynamic> base,
  required Map<String, dynamic> local,
  required Map<String, dynamic> server,
}) {
  final merged = <String, dynamic>{};
  final conflicts = <String>{};
  for (final field in local.keys) {
    final baseValue = base[field];
    final localValue = local[field];
    final serverValue = server[field];
    final changedHere = !_same(localValue, baseValue);
    final changedThere = !_same(serverValue, baseValue);
    if (changedHere && changedThere && !_same(localValue, serverValue)) {
      conflicts.add(field);
      merged[field] = localValue;
    } else if (changedHere) {
      merged[field] = localValue;
    } else {
      merged[field] = serverValue;
    }
  }
  return MergeResult(merged, conflicts);
}

bool _same(Object? a, Object? b) => jsonEncode(a) == jsonEncode(b);
