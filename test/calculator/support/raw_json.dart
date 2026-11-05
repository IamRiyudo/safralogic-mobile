import 'dart:convert';

import 'package:safralogic_mobile/features/calculator/engine/api/wire.dart';
import 'package:safralogic_mobile/features/calculator/engine/core/java_decimal.dart';

/// Decodifica JSON guardando o TEXTO de cada número ([RawNumber]), porque o
/// `jsonDecode` do Dart perde a escala (`3.50` vira `3.5`). Os vetores do Java
/// têm números JSON em alguns campos (resultado dos passos, doses); comparar o
/// texto prova a escala também nesses campos.
Object? decodeKeepingNumbers(String source) {
  final parser = _Parser(source);
  final value = parser.value();
  parser.skip();
  if (parser.i != source.length) throw FormatException('JSON com sobra em ${parser.i}');
  return value;
}

class _Parser {
  _Parser(this.s);

  final String s;
  int i = 0;

  void skip() {
    while (i < s.length && ' \n\r\t'.contains(s[i])) {
      i++;
    }
  }

  Object? value() {
    skip();
    final c = s[i];
    if (c == '{') return object();
    if (c == '[') return array();
    if (c == '"') return string();
    if (s.startsWith('true', i)) {
      i += 4;
      return true;
    }
    if (s.startsWith('false', i)) {
      i += 5;
      return false;
    }
    if (s.startsWith('null', i)) {
      i += 4;
      return null;
    }
    return number();
  }

  Map<String, Object?> object() {
    final map = <String, Object?>{};
    i++;
    skip();
    if (s[i] == '}') {
      i++;
      return map;
    }
    while (true) {
      skip();
      final key = string();
      skip();
      i++; // ':'
      map[key] = value();
      skip();
      if (s[i] == ',') {
        i++;
        continue;
      }
      i++; // '}'
      return map;
    }
  }

  List<Object?> array() {
    final list = <Object?>[];
    i++;
    skip();
    if (s[i] == ']') {
      i++;
      return list;
    }
    while (true) {
      list.add(value());
      skip();
      if (s[i] == ',') {
        i++;
        continue;
      }
      i++; // ']'
      return list;
    }
  }

  String string() {
    final start = i;
    i++;
    while (s[i] != '"') {
      if (s[i] == '\\') i++;
      i++;
    }
    i++;
    return jsonDecode(s.substring(start, i)) as String;
  }

  RawNumber number() {
    final start = i;
    while (i < s.length && '+-0123456789.eE'.contains(s[i])) {
      i++;
    }
    return RawNumber(JavaDecimal.parse(s.substring(start, i)));
  }
}

/// Compara a árvore da resposta do Dart (com [JavaDecimal] e [RawNumber]) com a
/// do Java lida por [decodeKeepingNumbers]. Devolve a primeira diferença, com o
/// caminho, ou nulo se forem idênticas (valor E escala).
String? firstDifference(Object? actual, Object? expected, [String path = r'$']) {
  if (expected is RawNumber) {
    final text = switch (actual) {
      RawNumber a => a.value.toString(),
      int a => a.toString(),
      _ => null,
    };
    return text == expected.value.toString() ? null : '$path: Java=${expected.value} Dart=$actual';
  }
  if (actual is JavaDecimal) {
    return expected is String && expected == actual.toString() ? null : '$path: Java=$expected Dart=$actual';
  }
  if (expected is Map) {
    if (actual is! Map) return '$path: Java=Map Dart=$actual';
    for (final key in {...expected.keys, ...actual.keys}) {
      if (!expected.containsKey(key)) return '$path.$key: só no Dart (${actual[key]})';
      if (!actual.containsKey(key)) return '$path.$key: só no Java (${expected[key]})';
      final d = firstDifference(actual[key], expected[key], '$path.$key');
      if (d != null) return d;
    }
    return null;
  }
  if (expected is List) {
    if (actual is! List) return '$path: Java=List Dart=$actual';
    if (actual.length != expected.length) return '$path: Java tem ${expected.length} itens, Dart ${actual.length}';
    for (var n = 0; n < expected.length; n++) {
      final d = firstDifference(actual[n], expected[n], '$path[$n]');
      if (d != null) return d;
    }
    return null;
  }
  return actual == expected ? null : '$path: Java=$expected Dart=$actual';
}
