/// Tradução de `SoilFertilityIndicesCalculator.java` (backend).
///
/// Índices do complexo sortivo conforme EMBRAPA SOLOS, Manual de Métodos de
/// Análise de Solo, 3. ed., 2017, Parte II, cap. 6. O arredondamento acontece só
/// na saída (ABNT NBR 5891, via `AgronomicRounding`): teores em duas casas e
/// percentuais em uma. As classes de m% e de PST são derivadas do percentual já
/// arredondado, para número e interpretação nunca divergirem.
library;

import '../core/java_decimal.dart';
import '../enums/agronomic_method.dart';
import '../enums/saturation_classes.dart';
import '../model/agronomic_rounding.dart';
import '../model/results.dart';
import '../model/soil_sample.dart';

const int _cationScale = 2;
const int _percentageScale = 1;

class SoilFertilityIndicesCalculator {
  const SoilFertilityIndicesCalculator();

  SoilFertilityIndices calculate(SoilSample sample) {
    final baseSaturation = _round(sample.baseSaturation(), _percentageScale);
    final aluminumSaturation = _round(sample.aluminumSaturation(), _percentageScale);
    final sodiumSaturation = _round(sample.sodiumSaturation(), _percentageScale);
    return SoilFertilityIndices(
      _round(sample.sumOfBases(), _cationScale)!,
      _round(sample.effectiveCec(), _cationScale),
      _round(sample.totalCec(), _cationScale)!,
      baseSaturation!,
      aluminumSaturation,
      AluminumSaturationClass.of(aluminumSaturation),
      sodiumSaturation,
      SodiumSaturationClass.of(sodiumSaturation),
      _steps(sample),
      AgronomicMethod.soilFertilityIndices,
    );
  }

  /// Fita na ordem da conta: conversão (se mmolc), SB, t, T, V%, m% e PST.
  static List<CalculationStep> _steps(SoilSample sample) => List.unmodifiable([
        ...SoilSampleSteps.conversion(sample),
        SoilSampleSteps.sumOfBases(sample),
        ...SoilSampleSteps.effectiveCec(sample),
        SoilSampleSteps.totalCec(sample),
        SoilSampleSteps.baseSaturation(sample, 'Saturação por bases (V%)', 'V%'),
        ...SoilSampleSteps.aluminumSaturation(sample),
        ...SoilSampleSteps.sodiumSaturation(sample),
      ]);

  static JavaDecimal? _round(JavaDecimal? value, int scale) => AgronomicRounding.round(value, scale);
}
