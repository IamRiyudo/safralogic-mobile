/// Leitura e validação do corpo dos pedidos (o que o Spring faz no controller).
///
/// O backend valida com Bean Validation (`@NotNull`, `@DecimalMin`,
/// `@DecimalMax`, `@Valid`) e responde 400 com as mensagens. Aqui cada campo
/// declara as mesmas restrições e as mesmas mensagens; o resultado é a lista de
/// violações. Quem chama decide o que fazer com ela ([RequestViolations]).
library;

import '../core/java_decimal.dart';

/// As violações de um pedido (mensagens do Bean Validation, na ordem em que
/// foram achadas). Vazio quer dizer pedido válido.
class RequestViolations implements Exception {
  RequestViolations([List<String>? messages]) : messages = messages ?? [];

  final List<String> messages;

  bool get isEmpty => messages.isEmpty;

  void add(String message) => messages.add(message);

  void throwIfAny() {
    if (messages.isNotEmpty) throw this;
  }

  @override
  String toString() => 'RequestViolations($messages)';
}

/// Um objeto JSON do pedido, com leitores tipados que acumulam violações.
class ObjectReader {
  ObjectReader(Object? json, this.violations) : _map = json is Map ? json.cast<String, Object?>() : null;

  final Map<String, Object?>? _map;
  final RequestViolations violations;

  bool get isPresent => _map != null;

  Object? raw(String key) => _map?[key];

  /// `BigDecimal` com `@NotNull`, `@DecimalMin` e `@DecimalMax` opcionais.
  JavaDecimal? decimal(
    String key, {
    String? notNull,
    String? min,
    bool minInclusive = true,
    String? minMessage,
    String? max,
    String? maxMessage,
  }) {
    final value = raw(key);
    if (value == null) {
      if (notNull != null) violations.add(notNull);
      return null;
    }
    final decimal = JavaDecimal.fromJson(value);
    if (min != null) {
      final cmp = decimal.compareTo(JavaDecimal.parse(min));
      if (minInclusive ? cmp < 0 : cmp <= 0) violations.add(minMessage!);
    }
    if (max != null && decimal.compareTo(JavaDecimal.parse(max)) > 0) violations.add(maxMessage!);
    return decimal;
  }

  /// Enum pelo código do Java; `@NotNull` opcional. Código desconhecido é erro
  /// de leitura do corpo (o Spring responde 400 antes de validar).
  T? enumValue<T>(String key, T Function(String) fromCode, {String? notNull}) {
    final value = raw(key);
    if (value == null) {
      if (notNull != null) violations.add(notNull);
      return null;
    }
    return fromCode(value as String);
  }

  String? string(String key) => raw(key) as String?;

  /// Objeto aninhado (`@Valid`); `@NotNull` opcional.
  ObjectReader? object(String key, {String? notNull}) {
    final value = raw(key);
    if (value == null) {
      if (notNull != null) violations.add(notNull);
      return null;
    }
    return ObjectReader(value, violations);
  }
}
