/// Tradução de `ProductPrice.java` e `LimeApplication.java` (backend).
///
/// Aplicação do calcário: QC = NC x SC/100 x PF/20 (NC para 0-20 cm). Fonte
/// citada pelo Java: Embrapa (2021), cap. 9, p. 170 (Borges, Girardi & Souza,
/// Calagem e adubação para os citros), e a 5ª Aproximação (CFSEMG, 1999, cap. 8).
library;

import '../core/java_decimal.dart';
import '../enums/simple_enums.dart';

/// `ProductPrice`: preço do corretivo para o custo da correção.
class ProductPrice {
  factory ProductPrice(JavaDecimal? pricePerTon, JavaDecimal? freightPerTon) {
    if (pricePerTon == null || pricePerTon.signum <= 0) {
      throw const AgroCalculationBusinessException(
        AgroCalculationErrorCode.outOfRange,
        'O preço do produto deve ser maior que zero',
      );
    }
    if (freightPerTon != null && freightPerTon.signum < 0) {
      throw AgroCalculationBusinessException(
        AgroCalculationErrorCode.negativeValue,
        'O frete não pode ser negativo: $freightPerTon',
      );
    }
    return ProductPrice._(pricePerTon, freightPerTon);
  }

  const ProductPrice._(this.pricePerTon, this.freightPerTon);

  /// `ProductPrice.of`: sem preço nem frete, sem custo; frete sem preço é recusado.
  static ProductPrice? of(JavaDecimal? pricePerTon, JavaDecimal? freightPerTon) {
    if (pricePerTon == null && freightPerTon == null) return null;
    if (pricePerTon == null) {
      throw const AgroCalculationBusinessException(
        AgroCalculationErrorCode.missingValue,
        'Informe o preço do produto junto com o frete',
      );
    }
    return ProductPrice(pricePerTon, freightPerTon);
  }

  final JavaDecimal pricePerTon;
  final JavaDecimal? freightPerTon;

  JavaDecimal get deliveredPerTon => freightPerTon == null ? pricePerTon : pricePerTon.add(freightPerTon!);
}

final JavaDecimal _referenceDepthCm = JavaDecimal.parse('20');
final JavaDecimal _fullAreaPercent = JavaDecimal.parse('100');
final JavaDecimal _minDepthCm = JavaDecimal.parse('5');
final JavaDecimal _maxDepthCm = JavaDecimal.parse('40');
final JavaDecimal _minSurfacePercent = JavaDecimal.one;

/// `LimeApplication`: profundidade de incorporação (PF) e superfície coberta (SC).
class LimeApplication {
  const LimeApplication._(this.incorporationDepthCm, this.coveredSurfacePercent);

  static const String sourceReference = 'Embrapa (2021), cap. 9; 5ª Aproximação (1999)';

  factory LimeApplication.of(JavaDecimal? incorporationDepthCm, JavaDecimal? coveredSurfacePercent) {
    final depth = incorporationDepthCm ?? _referenceDepthCm;
    final surface = coveredSurfacePercent ?? _fullAreaPercent;
    _requireWithin(depth, _minDepthCm, _maxDepthCm, 'Profundidade de incorporação fora da faixa de 5 a 40 cm: $depth');
    _requireWithin(
      surface,
      _minSurfacePercent,
      _fullAreaPercent,
      'Superfície coberta fora da faixa de 1 a 100 %: $surface',
    );
    return LimeApplication._(depth, surface);
  }

  factory LimeApplication.standard() => LimeApplication.of(null, null);

  final JavaDecimal incorporationDepthCm;
  final JavaDecimal coveredSurfacePercent;

  JavaDecimal get depthFactor => incorporationDepthCm.divideDecimal64(_referenceDepthCm);

  JavaDecimal get surfaceFactor => coveredSurfacePercent.divideDecimal64(_fullAreaPercent);

  JavaDecimal apply(JavaDecimal doseNumerator, JavaDecimal doseDenominator) => doseNumerator
      .multiply(coveredSurfacePercent)
      .multiply(incorporationDepthCm)
      .divideDecimal64(doseDenominator.multiply(_fullAreaPercent).multiply(_referenceDepthCm));

  bool get matchesReference =>
      incorporationDepthCm.compareTo(_referenceDepthCm) == 0 && coveredSurfacePercent.compareTo(_fullAreaPercent) == 0;

  bool get shallowerThanReference => incorporationDepthCm.compareTo(_referenceDepthCm) < 0;

  static void _requireWithin(JavaDecimal value, JavaDecimal min, JavaDecimal max, String message) {
    if (value.compareTo(min) < 0 || value.compareTo(max) > 0) {
      throw AgroCalculationBusinessException(AgroCalculationErrorCode.outOfRange, message);
    }
  }
}
