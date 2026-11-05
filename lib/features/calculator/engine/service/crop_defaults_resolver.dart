/// Tradução de `CropDefaultsResolver.java` e `CropDefaults.java` (backend).
///
/// Alvo da calagem e cultura do gesso a partir da cultura do talhão, uma tabela
/// por manual. Só entra valor que o manual afirma para a cultura; linha com
/// condição ou ausente do manual volta com o motivo. Fontes: Manual de calagem
/// e adubação RS/SC, 11. ed., SBCS, 2016, Tabela 5.1; Boletim 100 (Raij et al.,
/// IAC, 2. ed., 1996); Circular Técnica 33 (Sousa & Lobato, Embrapa Cerrados,
/// 1996); 5ª Aproximação (CFSEMG, 1999), Quadro 8.1; Circular Técnica 32
/// (Embrapa Cerrados, 2005) para o ciclo do gesso.
library;

import '../enums/field_crop.dart';
import '../enums/liming_crop.dart';
import '../enums/simple_enums.dart';
import '../enums/soil_region.dart';
import '../enums/units.dart';

/// `CropDefaults.LimingTarget`.
class LimingTarget {
  const LimingTarget(this.targetPh, this.targetBaseSaturation, this.limingCrop, this.source, this.note);

  final TargetPh? targetPh;
  final int? targetBaseSaturation;
  final LimingCrop? limingCrop;
  final String source;
  final String? note;
}

/// `CropDefaults.GypsumCrop`.
class GypsumCrop {
  const GypsumCrop(this.cropCycleType, this.cycleReason, this.boletim100Crop);

  static const String cycleSource = 'Circular Técnica 32, Embrapa Cerrados, 2005';
  static const String boletim100Source = 'Boletim 100, IAC, 2. ed., 1996, item 6.4';

  final CropCycleType? cropCycleType;
  final String? cycleReason;
  final Boletim100GypsumCrop boletim100Crop;
}

/// `CropDefaults`.
class CropDefaults {
  const CropDefaults(this.crop, this.liming, this.limingReason, this.gypsum);

  factory CropDefaults.unknown(String reason) => CropDefaults(null, null, reason, null);

  final FieldCrop? crop;
  final LimingTarget? liming;
  final String? limingReason;
  final GypsumCrop? gypsum;
}

const String _southSource = 'Manual RS/SC, 2016, Tabela 5.1';
const String _southRotationNote =
    'Em rotação, o manual manda usar o pH de referência da cultura mais sensível (Tabela 5.1).';
const String _saoPauloSource = 'Boletim 100, IAC, 2. ed., 1996';
const String _cerradoSource = 'Circular Técnica 33, Embrapa Cerrados, 1996';
const String _minasGeraisSource = '5ª Aproximação, CFSEMG, 1999, Quadro 8.1';

/// Manual RS/SC 2016, Tabela 5.1 (p. 68). Algodão e café não constam.
const Map<FieldCrop, TargetPh> _southReferencePh = {
  FieldCrop.apple: TargetPh.ph65,
  FieldCrop.alfalfa: TargetPh.ph65,
  FieldCrop.soybean: TargetPh.ph60,
  FieldCrop.corn: TargetPh.ph60,
  FieldCrop.wheat: TargetPh.ph60,
  FieldCrop.bean: TargetPh.ph60,
  FieldCrop.sorghum: TargetPh.ph60,
  FieldCrop.whiteOat: TargetPh.ph60,
  FieldCrop.blackOat: TargetPh.ph60,
  FieldCrop.rye: TargetPh.ph60,
  FieldCrop.barley: TargetPh.ph60,
  FieldCrop.uplandRice: TargetPh.ph60,
  FieldCrop.sunflower: TargetPh.ph60,
  FieldCrop.peanut: TargetPh.ph60,
  FieldCrop.canola: TargetPh.ph60,
  FieldCrop.tobacco: TargetPh.ph60,
  FieldCrop.tomato: TargetPh.ph60,
  FieldCrop.sugarcane: TargetPh.ph60,
  FieldCrop.citrus: TargetPh.ph60,
  FieldCrop.banana: TargetPh.ph60,
  FieldCrop.grape: TargetPh.ph60,
  FieldCrop.potato: TargetPh.ph55,
};

const Map<FieldCrop, int> _saoPauloBaseSaturation = {
  FieldCrop.uplandRice: 50,
  FieldCrop.irrigatedRice: 50,
  FieldCrop.whiteOat: 70,
  FieldCrop.blackOat: 50,
  FieldCrop.rye: 50,
  FieldCrop.barley: 70,
  FieldCrop.coffee: 50,
  FieldCrop.cotton: 70,
  FieldCrop.banana: 60,
  FieldCrop.citrus: 70,
  FieldCrop.tomato: 80,
  FieldCrop.bean: 70,
  FieldCrop.soybean: 60,
  FieldCrop.sugarcane: 60,
};

const Map<FieldCrop, LimingCrop> _minasGeraisCrops = {
  FieldCrop.soybean: LimingCrop.beanSoybeanGreenManure,
  FieldCrop.bean: LimingCrop.beanSoybeanGreenManure,
  FieldCrop.corn: LimingCrop.cornSorghum,
  FieldCrop.sorghum: LimingCrop.cornSorghum,
  FieldCrop.wheat: LimingCrop.wheat,
  FieldCrop.uplandRice: LimingCrop.uplandRice,
  FieldCrop.irrigatedRice: LimingCrop.irrigatedRice,
  FieldCrop.cotton: LimingCrop.cotton,
  FieldCrop.peanut: LimingCrop.peanut,
  FieldCrop.tobacco: LimingCrop.tobacco,
  FieldCrop.potato: LimingCrop.potatoSweetPotato,
  FieldCrop.tomato: LimingCrop.tomatoPeppers,
  FieldCrop.sugarcane: LimingCrop.sugarcane,
  FieldCrop.cassava: LimingCrop.cassava,
  FieldCrop.coffee: LimingCrop.coffee,
  FieldCrop.citrus: LimingCrop.citrus,
  FieldCrop.banana: LimingCrop.banana,
  FieldCrop.grape: LimingCrop.grape,
  FieldCrop.apple: LimingCrop.temperateFruits,
  FieldCrop.alfalfa: LimingCrop.pastureLeucaenaAlfalfa,
  FieldCrop.eucalyptus: LimingCrop.eucalyptusPlantation,
};

/// Tabela 5.1, "Sem pH de referência": tolerantes à acidez.
const Set<FieldCrop> _southWithoutReference = {FieldCrop.cassava, FieldCrop.eucalyptus, FieldCrop.yerbaMate};

const String _saoPauloOrganicMatterRule =
    'O Boletim 100 indica V 70%, ou 50% em solos com matéria orgânica acima de 50 g/dm³: '
    'escolha pelo teor de MO do laudo.';
const Map<FieldCrop, String> _saoPauloConditional = {
  FieldCrop.corn: _saoPauloOrganicMatterRule,
  FieldCrop.sorghum: _saoPauloOrganicMatterRule,
  FieldCrop.wheat:
      'O Boletim 100 indica V 70% para o trigo, ou 60% para cultivares tolerantes '
      'à acidez (IAC-24, IAC-120): escolha pela cultivar.',
};

/// Boletim 100, item 6.4: as demais culturas seguem o critério geral.
const Map<FieldCrop, Boletim100GypsumCrop> _boletim100GypsumCrops = {
  FieldCrop.sugarcane: Boletim100GypsumCrop.sugarcane,
  FieldCrop.coffee: Boletim100GypsumCrop.coffee,
  FieldCrop.alfalfa: Boletim100GypsumCrop.alfalfaGroupILegumes,
};

class CropDefaultsResolver {
  const CropDefaultsResolver();

  CropDefaults resolve(SoilRegion region, String? cropText) {
    if (cropText == null || cropText.trim().isEmpty) {
      return CropDefaults.unknown('O talhão não tem cultura cadastrada: escolha o alvo pelo manual.');
    }
    final crop = FieldCrop.match(cropText);
    if (crop == null) {
      return CropDefaults.unknown(
        'A cultura "${cropText.trim()}" não está na tabela da calculadora: escolha o alvo pelo manual.',
      );
    }
    return _resolveKnown(region, crop);
  }

  static CropDefaults _resolveKnown(SoilRegion region, FieldCrop crop) {
    final liming = _limingTarget(region, crop);
    final reason = liming == null ? _limingReason(region, crop) : null;
    return CropDefaults(crop, liming, reason, _gypsum(crop));
  }

  static LimingTarget? _limingTarget(SoilRegion region, FieldCrop crop) {
    switch (region) {
      case SoilRegion.south:
        return _southReferencePh.containsKey(crop)
            ? LimingTarget(_southReferencePh[crop], null, null, _southSource, _southRotationNote)
            : null;
      case SoilRegion.saoPaulo:
        return _saoPauloBaseSaturation.containsKey(crop)
            ? LimingTarget(null, _saoPauloBaseSaturation[crop], null, _saoPauloSource, null)
            : null;
      case SoilRegion.cerrado:
        return crop == FieldCrop.soybean ? const LimingTarget(null, 50, null, _cerradoSource, null) : null;
      case SoilRegion.minasGerais:
        final row = _minasGeraisCrops[crop];
        return row == null ? null : LimingTarget(null, row.targetBaseSaturation, row, _minasGeraisSource, null);
      case SoilRegion.undefined:
        return null;
    }
  }

  static String _limingReason(SoilRegion region, FieldCrop crop) {
    final name = crop.label;
    switch (region) {
      case SoilRegion.south:
        if (crop == FieldCrop.irrigatedRice) {
          return 'No arroz irrigado o pH de referência depende do sistema: 5,5 na semeadura em '
              'solo seco; sem referência no pré-germinado ou no transplante de mudas (Tabela 5.1).';
        }
        return _southWithoutReference.contains(crop)
            ? 'O Manual RS/SC não traz pH de referência para $name (Tabela 5.1): a cultura '
                  'tolera a acidez e o calcário entra para suprir Ca e Mg.'
            : '$name não consta na Tabela 5.1 do Manual RS/SC: escolha o pH pelo manual.';
      case SoilRegion.saoPaulo:
        return _saoPauloConditional[crop] ?? 'Sem V% conferido do Boletim 100 para $name: escolha o V2 pelo manual.';
      case SoilRegion.cerrado:
        return 'A Circular Técnica 33 (Embrapa Cerrados) afirma V 50% só para a soja: '
            'escolha o V2 de $name pelo manual.';
      case SoilRegion.minasGerais:
        return '$name não consta no Quadro 8.1 da 5ª Aproximação: escolha o alvo pelo manual.';
      case SoilRegion.undefined:
        return 'Sem região de manual para a UF da fazenda: escolha o alvo pelo manual.';
    }
  }

  static GypsumCrop _gypsum(FieldCrop crop) {
    final boletim100Crop = _boletim100GypsumCrops[crop] ?? Boletim100GypsumCrop.general;
    if (crop.cycle == null) {
      return GypsumCrop(
        null,
        '${crop.label} é semiperene e a Circular Técnica 32 só separa '
        'culturas anuais e perenes: escolha o ciclo.',
        boletim100Crop,
      );
    }
    return GypsumCrop(crop.cycle, null, boletim100Crop);
  }
}
