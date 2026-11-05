/// Formato de fio da calculadora local: o mesmo JSON que o backend devolve.
///
/// O Java escreve cada `BigDecimal` das respostas de dois jeitos (Jackson):
/// com `@JsonFormat(shape = STRING)` vira texto e guarda a escala ("3.00"); sem
/// ele vira número JSON. [RawNumber] marca o segundo caso; [toWire] converte a
/// árvore para o que `jsonDecode` do app entregaria da resposta do servidor
/// (texto fica texto; número vira `int` ou `double`).
library;

import '../core/java_decimal.dart';

/// Número JSON de um `BigDecimal` sem `@JsonFormat(STRING)` (ex.: o resultado
/// de um passo da fita). Guarda o decimal para comparar a escala nos testes.
class RawNumber {
  const RawNumber(this.value);

  final JavaDecimal value;

  @override
  String toString() => value.toString();
}

/// Árvore da resposta -> o que o app lê com `jsonDecode`. [JavaDecimal] vira o
/// texto de `toString()` (a forma `STRING` do Jackson).
Object? toWire(Object? node) {
  if (node is JavaDecimal) return node.toString();
  if (node is RawNumber) return numberFromJsonText(node.value.toString());
  if (node is Map) return {for (final e in node.entries) e.key as String: toWire(e.value)};
  if (node is List) return [for (final item in node) toWire(item)];
  return node;
}

/// `jsonDecode` de um literal numérico: inteiro vira `int`; com fração ou
/// expoente vira `double`.
num numberFromJsonText(String text) {
  final asInt = int.tryParse(text);
  return asInt ?? double.parse(text);
}
