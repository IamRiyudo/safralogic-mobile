/// Decimal de precisão arbitrária que replica o `java.math.BigDecimal` nas
/// operações que o domínio da calculadora do backend usa.
///
/// Por que existe: o pacote `decimal` do pub devolve `Rational` na divisão e
/// não expõe modo de arredondamento; a paridade com o Java exige a mesma escala
/// e o mesmo arredondamento (ABNT NBR 5891, `HALF_EVEN`, em
/// `AgronomicRounding.java`) em cada passo.
///
/// Semântica copiada do JDK (`BigDecimal`): valor = `unscaled` x 10^-`scale`;
/// `add`/`subtract` ficam na maior escala; `multiply` soma as escalas;
/// `divide` sem contexto é exato e lança se a dízima não termina; `divide` com
/// `MathContext.DECIMAL64` (16 dígitos, HALF_EVEN) devolve a escala preferida
/// (escala do dividendo menos a do divisor) quando o quociente é exato.
library;

/// `java.math.RoundingMode`, só os modos que o domínio usa.
enum JavaRoundingMode {
  /// `RoundingMode.HALF_EVEN`: o empate vai para o algarismo par (NBR 5891).
  halfEven,

  /// `RoundingMode.HALF_UP`: o empate se afasta do zero.
  halfUp,
}

/// `java.lang.ArithmeticException` (divisão por zero, dízima sem fim).
class JavaArithmeticException implements Exception {
  const JavaArithmeticException(this.message);

  final String message;

  @override
  String toString() => 'ArithmeticException: $message';
}

final BigInt _ten = BigInt.from(10);
final BigInt _two = BigInt.two;
final Map<int, BigInt> _powers = <int, BigInt>{};

BigInt _pow10(int n) => _powers.putIfAbsent(n, () => _ten.pow(n));

int _digits(BigInt v) => v == BigInt.zero ? 1 : v.abs().toString().length;

/// Quociente inteiro de `n / d` (d > 0) arredondado conforme [mode], com o
/// sinal de [n]. Equivale ao `divideAndRound` do JDK.
BigInt _divideAndRound(BigInt n, BigInt d, JavaRoundingMode mode) {
  final negative = n.isNegative;
  final absN = n.abs();
  var q = absN ~/ d;
  final r = absN - q * d;
  if (r != BigInt.zero) {
    final cmp = (r * _two).compareTo(d);
    final up = switch (mode) {
      JavaRoundingMode.halfEven => cmp > 0 || (cmp == 0 && q.isOdd),
      JavaRoundingMode.halfUp => cmp >= 0,
    };
    if (up) q += BigInt.one;
  }
  return negative ? -q : q;
}

class JavaDecimal implements Comparable<JavaDecimal> {
  const JavaDecimal(this.unscaled, this.scale);

  /// Como `new BigDecimal(String)`: sinal, dígitos, ponto e expoente opcionais.
  /// A escala é a das casas digitadas ("2.50" tem escala 2).
  factory JavaDecimal.parse(String text) {
    final match = _grammar.firstMatch(text.trim());
    if (match == null) {
      throw FormatException('Número decimal inválido: "$text"');
    }
    final sign = match.group(1) == '-' ? '-' : '';
    final intPart = match.group(2) ?? '';
    final fracPart = match.group(3) ?? '';
    final exponent = int.tryParse((match.group(4) ?? '0').replaceFirst('+', '')) ?? 0;
    final digits = '$intPart$fracPart';
    if (digits.isEmpty) {
      throw FormatException('Número decimal inválido: "$text"');
    }
    return JavaDecimal(BigInt.parse('$sign$digits'), fracPart.length - exponent);
  }

  /// `BigDecimal.valueOf(long)`.
  factory JavaDecimal.fromInt(int value) => JavaDecimal(BigInt.from(value), 0);

  /// Número do JSON como o Jackson o lê: o texto digitado vira `BigDecimal`.
  /// `double` entra pela forma curta de `toString` (o app manda `3.0`, e o
  /// servidor lê escala 1); `String` e `int` mantêm a escala digitada.
  factory JavaDecimal.fromJson(Object value) {
    if (value is JavaDecimal) return value;
    if (value is int) return JavaDecimal.fromInt(value);
    if (value is num) return JavaDecimal.parse(value.toString());
    if (value is String) return JavaDecimal.parse(value);
    throw FormatException('Valor numérico inválido: $value');
  }

  static final RegExp _grammar = RegExp(r'^([+-])?(\d*)(?:\.(\d*))?(?:[eE]([+-]?\d+))?$');

  static final JavaDecimal zero = JavaDecimal.fromInt(0);
  static final JavaDecimal one = JavaDecimal.fromInt(1);
  static final JavaDecimal two = JavaDecimal.fromInt(2);
  static final JavaDecimal ten = JavaDecimal.fromInt(10);
  static final JavaDecimal hundred = JavaDecimal.fromInt(100);
  static final JavaDecimal thousand = JavaDecimal.fromInt(1000);

  /// `MathContext.DECIMAL64`: 16 dígitos, HALF_EVEN.
  static const int decimal64Precision = 16;

  final BigInt unscaled;
  final int scale;

  int get signum => unscaled.sign;

  bool get isZero => unscaled == BigInt.zero;

  /// Número de dígitos do não escalado (`BigDecimal.precision()`).
  int get precision => _digits(unscaled);

  JavaDecimal add(JavaDecimal o) {
    if (scale == o.scale) return JavaDecimal(unscaled + o.unscaled, scale);
    if (scale > o.scale) {
      return JavaDecimal(unscaled + o.unscaled * _pow10(scale - o.scale), scale);
    }
    return JavaDecimal(unscaled * _pow10(o.scale - scale) + o.unscaled, o.scale);
  }

  JavaDecimal subtract(JavaDecimal o) => add(o.negate());

  JavaDecimal multiply(JavaDecimal o) => JavaDecimal(unscaled * o.unscaled, scale + o.scale);

  JavaDecimal negate() => JavaDecimal(-unscaled, scale);

  JavaDecimal abs() => signum < 0 ? negate() : this;

  JavaDecimal max(JavaDecimal o) => compareTo(o) >= 0 ? this : o;

  JavaDecimal min(JavaDecimal o) => compareTo(o) <= 0 ? this : o;

  /// `compareTo` do Java: compara o valor e ignora a escala (2.0 == 2.00).
  @override
  int compareTo(JavaDecimal o) {
    // Como o Java: sempre -1, 0 ou 1.
    if (scale == o.scale) return unscaled.compareTo(o.unscaled).sign;
    if (scale > o.scale) return unscaled.compareTo(o.unscaled * _pow10(scale - o.scale)).sign;
    return (unscaled * _pow10(o.scale - scale)).compareTo(o.unscaled).sign;
  }

  /// `BigDecimal.equals`: valor e escala iguais (2.0 != 2.00).
  @override
  bool operator ==(Object other) => other is JavaDecimal && other.scale == scale && other.unscaled == unscaled;

  @override
  int get hashCode => Object.hash(unscaled, scale);

  /// `setScale(newScale, mode)`.
  JavaDecimal setScale(int newScale, JavaRoundingMode mode) {
    if (newScale == scale) return this;
    if (newScale > scale) {
      return JavaDecimal(unscaled * _pow10(newScale - scale), newScale);
    }
    return JavaDecimal(_divideAndRound(unscaled, _pow10(scale - newScale), mode), newScale);
  }

  /// `stripTrailingZeros()`: o zero volta como `0` (escala 0).
  JavaDecimal stripTrailingZeros() {
    if (isZero) return zero;
    var u = unscaled;
    var s = scale;
    while (u % _ten == BigInt.zero) {
      u ~/= _ten;
      s--;
    }
    return JavaDecimal(u, s);
  }

  /// `movePointRight(n)`: escala nunca fica negativa no resultado.
  JavaDecimal movePointRight(int n) {
    if (n == 0) return this;
    final moved = JavaDecimal(unscaled, scale - n);
    return moved.scale < 0 ? moved.setScale(0, JavaRoundingMode.halfEven) : moved;
  }

  /// `toBigInteger()`: trunca para o zero.
  BigInt toBigInt() {
    if (scale <= 0) return unscaled * _pow10(-scale);
    return unscaled ~/ _pow10(scale);
  }

  /// `divide(BigDecimal)`: quociente exato; lança [JavaArithmeticException]
  /// quando a expansão decimal não termina.
  JavaDecimal divide(JavaDecimal o) {
    if (o.isZero) {
      throw JavaArithmeticException(isZero ? 'Division undefined' : 'Division by zero');
    }
    final preferred = scale - o.scale;
    if (isZero) return JavaDecimal(BigInt.zero, preferred);
    final g = unscaled.abs().gcd(o.unscaled.abs());
    var num = unscaled.abs() ~/ g;
    var den = o.unscaled.abs() ~/ g;
    var twos = 0;
    var fives = 0;
    final five = BigInt.from(5);
    while (den % _two == BigInt.zero) {
      den ~/= _two;
      twos++;
    }
    while (den % five == BigInt.zero) {
      den ~/= five;
      fives++;
    }
    if (den != BigInt.one) {
      throw const JavaArithmeticException('Non-terminating decimal expansion; no exact representable decimal result.');
    }
    // num / (2^a 5^b) = num * 10^k / 10^k / (2^a 5^b), com k = max(a, b).
    final k = twos > fives ? twos : fives;
    var q = num * _pow10(k) ~/ (_two.pow(twos) * five.pow(fives));
    if ((unscaled.isNegative) != (o.unscaled.isNegative)) q = -q;
    // Escala mínima que representa o quociente, nunca abaixo da preferida.
    return JavaDecimal(q, preferred + k).stripToScale(preferred);
  }

  /// `divide(BigDecimal, MathContext.DECIMAL64)`.
  JavaDecimal divideDecimal64(JavaDecimal o) {
    if (o.isZero) {
      throw JavaArithmeticException(isZero ? 'Division undefined' : 'Division by zero');
    }
    final preferred = scale - o.scale;
    if (isZero) return JavaDecimal(BigInt.zero, preferred);
    final negative = unscaled.isNegative != o.unscaled.isNegative;
    final a = unscaled.abs();
    final b = o.unscaled.abs();
    // k escolhido para que a / b x 10^k tenha pelo menos 17 dígitos inteiros.
    final k = decimal64Precision + 2 + _digits(b) - _digits(a);
    var num = a;
    var den = b;
    if (k >= 0) {
      num = a * _pow10(k);
    } else {
      den = b * _pow10(-k);
    }
    final intQuotient = num ~/ den;
    final d = _digits(intQuotient) - decimal64Precision;
    final scaledDen = den * _pow10(d);
    var q = num ~/ scaledDen;
    final r = num - q * scaledDen;
    var exact = r == BigInt.zero;
    if (!exact) {
      final cmp = (r * _two).compareTo(scaledDen);
      if (cmp > 0 || (cmp == 0 && q.isOdd)) q += BigInt.one;
    }
    var resultScale = preferred + k - d;
    if (_digits(q) > decimal64Precision) {
      q ~/= _ten;
      resultScale--;
    }
    final result = JavaDecimal(negative ? -q : q, resultScale);
    return exact ? result.stripToScale(preferred) : result;
  }

  /// Tira zeros à direita enquanto a escala for maior que [target] (o
  /// `createAndStripZerosToMatchScale` do JDK).
  JavaDecimal stripToScale(int target) {
    var u = unscaled;
    var s = scale;
    if (u == BigInt.zero) return this;
    while (s > target && u % _ten == BigInt.zero) {
      u ~/= _ten;
      s--;
    }
    return JavaDecimal(u, s);
  }

  /// `toPlainString()`: nunca usa notação científica.
  String toPlainString() {
    final negative = unscaled.isNegative;
    final digits = unscaled.abs().toString();
    String body;
    if (scale <= 0) {
      body = unscaled == BigInt.zero ? '0' : digits + '0' * (-scale);
    } else if (digits.length > scale) {
      body = '${digits.substring(0, digits.length - scale)}.${digits.substring(digits.length - scale)}';
    } else {
      body = '0.${'0' * (scale - digits.length)}$digits';
    }
    return negative ? '-$body' : body;
  }

  /// `toString()` do Java: notação científica quando a escala é negativa ou o
  /// expoente ajustado é menor que -6 (a forma que o Jackson escreve).
  @override
  String toString() {
    if (scale == 0) return unscaled.toString();
    final negative = unscaled.isNegative;
    final digits = unscaled.abs().toString();
    final adjusted = -scale + (digits.length - 1);
    if (scale >= 0 && adjusted >= -6) return toPlainString();
    final buffer = StringBuffer(negative ? '-' : '')..write(digits[0]);
    if (digits.length > 1) {
      buffer
        ..write('.')
        ..write(digits.substring(1));
    }
    if (adjusted != 0) {
      buffer
        ..write('E')
        ..write(adjusted > 0 ? '+' : '')
        ..write(adjusted);
    }
    return buffer.toString();
  }
}
