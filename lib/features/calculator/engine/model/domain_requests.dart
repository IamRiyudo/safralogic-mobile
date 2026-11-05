/// Tradução dos pedidos de domínio (backend, `domain/dto`):
/// `LimingRequirementDomainRequest`, `SmpLimingDomainRequest`,
/// `GypsumRequirementDomainRequest`, `Boletim100GypsumDomainRequest` e
/// `AluminumCalciumMagnesiumLimingDomainRequest`. Só dados; as fontes vivem nas
/// calculadoras que os consomem.
library;

import '../core/java_decimal.dart';
import '../enums/liming_crop.dart';
import '../enums/simple_enums.dart';
import '../enums/units.dart';
import 'inputs.dart';
import 'soil_sample.dart';

class LimingRequirementDomainRequest {
  const LimingRequirementDomainRequest(
    this.sample,
    this.targetBaseSaturation,
    this.limestonePrnt,
    this.areaHectares,
    this.application,
    this.price,
  );

  final SoilSample sample;
  final JavaDecimal targetBaseSaturation;
  final JavaDecimal limestonePrnt;
  final JavaDecimal? areaHectares;
  final LimeApplication? application;
  final ProductPrice? price;
}

class SmpLimingDomainRequest {
  const SmpLimingDomainRequest(
    this.smpIndex,
    this.targetPh,
    this.limestonePrnt,
    this.areaHectares,
    this.application,
    this.organicMatterPercent,
    this.aluminum,
    this.aluminumUnit,
    this.price,
  );

  final JavaDecimal smpIndex;
  final TargetPh targetPh;
  final JavaDecimal limestonePrnt;
  final JavaDecimal? areaHectares;
  final LimeApplication? application;
  final JavaDecimal? organicMatterPercent;
  final JavaDecimal? aluminum;
  final CationUnit? aluminumUnit;
  final ProductPrice? price;
}

class GypsumRequirementDomainRequest {
  const GypsumRequirementDomainRequest(
    this.clayContent,
    this.clayUnit,
    this.cropCycleType,
    this.subsurfaceAluminumSaturation,
    this.subsurfaceCalcium,
    this.calciumUnit,
    this.areaHectares,
    this.price,
  );

  final JavaDecimal clayContent;
  final ClayUnit clayUnit;
  final CropCycleType cropCycleType;
  final JavaDecimal? subsurfaceAluminumSaturation;
  final JavaDecimal? subsurfaceCalcium;
  final CationUnit? calciumUnit;
  final JavaDecimal? areaHectares;
  final ProductPrice? price;
}

class Boletim100GypsumDomainRequest {
  const Boletim100GypsumDomainRequest(
    this.clayContent,
    this.clayUnit,
    this.crop,
    this.subsurfaceAluminumSaturation,
    this.subsurfaceCalcium,
    this.calciumUnit,
    this.areaHectares,
    this.price,
  );

  final JavaDecimal clayContent;
  final ClayUnit clayUnit;
  final Boletim100GypsumCrop? crop;
  final JavaDecimal? subsurfaceAluminumSaturation;
  final JavaDecimal? subsurfaceCalcium;
  final CationUnit? calciumUnit;
  final JavaDecimal? areaHectares;
  final ProductPrice? price;
}

class AluminumCalciumMagnesiumLimingDomainRequest {
  const AluminumCalciumMagnesiumLimingDomainRequest(
    this.sample,
    this.clayPercent,
    this.remainingPhosphorus,
    this.maxAluminumSaturation,
    this.requiredCalciumMagnesium,
    this.limestonePrnt,
    this.areaHectares,
    this.application,
    this.crop,
    this.price,
  );

  final SoilSample sample;
  final JavaDecimal? clayPercent;
  final JavaDecimal? remainingPhosphorus;
  final JavaDecimal? maxAluminumSaturation;
  final JavaDecimal? requiredCalciumMagnesium;
  final JavaDecimal limestonePrnt;
  final JavaDecimal? areaHectares;
  final LimeApplication? application;
  final LimingCrop? crop;
  final ProductPrice? price;
}
