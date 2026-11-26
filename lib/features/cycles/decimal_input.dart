/// Leitura dos números digitados nos formulários de safra e custo, no padrão do
/// web (`lerDecimalBrasileiro`): o ponto é milhar só quando forma grupos de 3
/// dígitos, a vírgula é decimal. Em branco é "vazio", nunca zero.
class Reading {
  const Reading._(this.value, this.error, this._kind);

  const Reading.empty() : this._(null, null, _Kind.empty);
  const Reading.value(double value) : this._(value, null, _Kind.value);
  const Reading.invalid([String? error]) : this._(null, error, _Kind.invalid);

  final double? value;

  /// Mensagem para o campo, em português; nula quando o valor está certo.
  final String? error;
  final _Kind _kind;

  bool get isEmpty => _kind == _Kind.empty;
  bool get isInvalid => _kind == _Kind.invalid;
}

enum _Kind { empty, value, invalid }

final _typed = RegExp(r'^-?(?:\d+(?:[.,]\d*)?|[.,]\d+)$');
final _thousands = RegExp(r'^-?[1-9]\d{0,2}(?:\.\d{3})+(?:,\d*)?$');

Reading readBrazilianDecimal(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return const Reading.empty();
  if (_thousands.hasMatch(text)) {
    return Reading.value(double.parse(text.replaceAll('.', '').replaceAll(',', '.')));
  }
  if (!_typed.hasMatch(text)) return const Reading.invalid();
  return Reading.value(double.parse(text.replaceAll(',', '.')));
}

int _decimalPlaces(double v) {
  final s = v.toString();
  if (s.contains('e')) return 1 << 30;
  final dot = s.indexOf('.');
  if (dot < 0) return 0;
  final frac = s.substring(dot + 1);
  return frac == '0' ? 0 : frac.length;
}

/// Mensagem do limite do servidor que o número passa, ou nulo se cabe.
String? _overLimit(double v, {required int integers, required int places, required bool harvestStyle}) {
  if (_decimalPlaces(v) > places) {
    return harvestStyle ? 'Use até $places casas decimais.' : 'Use até $places casas depois da vírgula.';
  }
  if (v.abs().truncate().toString().length > integers) {
    return 'Use até $integers dígitos antes da vírgula.';
  }
  return null;
}

Reading _bounded(
  String raw, {
  required bool allowZero,
  required String invalidMessage,
  required int integers,
  required int places,
  required bool harvestStyle,
}) {
  final r = readBrazilianDecimal(raw);
  if (r.isEmpty) return r;
  final v = r.value;
  if (r.isInvalid || v == null || v < 0 || (!allowZero && v <= 0)) return Reading.invalid(invalidMessage);
  final over = _overLimit(v, integers: integers, places: places, harvestStyle: harvestStyle);
  return over == null ? r : Reading.invalid(over);
}

/// Custo da operação (`CostValue`): 0 ou mais, 10 inteiros, 2 casas.
Reading readCost(String raw) => _bounded(
      raw,
      allowZero: true,
      invalidMessage: 'Digite um valor em reais, igual ou maior que zero.',
      integers: 10,
      places: 2,
      harvestStyle: false,
    );

/// Preço esperado (`ExpectedPriceRequest`): maior que zero, 8 inteiros, 2 casas.
Reading readExpectedPrice(String raw) => _bounded(
      raw,
      allowZero: false,
      invalidMessage: 'Digite um preço maior que zero, ou deixe em branco para apagar.',
      integers: 8,
      places: 2,
      harvestStyle: false,
    );

/// Sacas colhidas (`RecordHarvestRequest`): obrigatório no formulário, 0 ou mais.
Reading readHarvestBags(String raw) => _bounded(
      raw,
      allowZero: true,
      invalidMessage: 'Digite um número igual ou maior que zero.',
      integers: 10,
      places: 2,
      harvestStyle: true,
    );

Reading readHarvestArea(String raw) => _bounded(
      raw,
      allowZero: false,
      invalidMessage: 'Digite uma área maior que zero, ou deixe vazio.',
      integers: 8,
      places: 4,
      harvestStyle: true,
    );

Reading readSalePrice(String raw) => _bounded(
      raw,
      allowZero: false,
      invalidMessage: 'Digite um preço maior que zero, ou deixe vazio.',
      integers: 8,
      places: 2,
      harvestStyle: true,
    );

/// O valor como volta ao campo: vírgula decimal, sem milhar (o campo lê o ponto
/// como milhar) e pelo menos 2 casas.
String decimalText(double? v, int maxPlaces) {
  if (v == null) return '';
  var s = v.toStringAsFixed(maxPlaces);
  final dot = s.indexOf('.');
  var end = s.length;
  while (end > dot + 3 && s[end - 1] == '0') {
    end--;
  }
  s = s.substring(0, end);
  return s.replaceAll('.', ',');
}
