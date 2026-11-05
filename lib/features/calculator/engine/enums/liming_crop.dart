/// Tradução de `LimingCrop.java` (backend): Quadro 8.1 da 5ª Aproximação
/// (CFSEMG, 1999, cap. 8, p. 48-50), transcrito na íntegra: para cada cultura,
/// a saturação por Al máxima tolerada (mt, %), o Ca+Mg exigido (X, cmolc/dm3),
/// a saturação por bases esperada (Ve, %) e, quando o manual traz, o limite de
/// calcário por aplicação e a observação.
library;

import '../core/java_decimal.dart';

const String _pastureNote =
    "Para o estabelecimento de pastagens, prever o cálculo da calagem para "
    "incorporação na camada de 0 a 20 cm. Para pastagens já formadas, o cálculo da QC deverá ser "
    "feito prevendo-se a incorporação natural na camada de 0 a 5 cm.";

enum LimingCrop {
  uplandRice("UPLAND_RICE", "Arroz sequeiro", "Cereais", 25, "2.0", 50, "3", null),
  irrigatedRice("IRRIGATED_RICE", "Arroz irrigado", "Cereais", 25, "2.0", 50, "4", null),
  cornSorghum("CORN_SORGHUM", "Milho e sorgo", "Cereais", 15, "2.0", 50, "6", null),
  wheat("WHEAT", "Trigo (sequeiro ou irrigado)", "Cereais", 15, "2.0", 50, "4", null),
  beanSoybeanGreenManure(
    "BEAN_SOYBEAN_GREEN_MANURE",
    "Feijão, soja e adubos verdes",
    "Leguminosas",
    20,
    "2.0",
    50,
    null,
    null,
  ),
  otherLegumes("OTHER_LEGUMES", "Outras leguminosas", "Leguminosas", 20, "2.0", 50, null, null),
  peanut("PEANUT", "Amendoim", "Oleaginosas", 5, "3.0", 70, null, null),
  castorBean("CASTOR_BEAN", "Mamona", "Oleaginosas", 10, "2.5", 60, null, null),
  cotton("COTTON", "Algodão", "Plantas fibrosas", 10, "2.5", 60, null, "Utilizar calcário contendo magnésio"),
  sunnHemp("SUNN_HEMP", "Crotalária-juncea", "Plantas fibrosas", 5, "3.0", 70, null, null),
  newZealandFlax("NEW_ZEALAND_FLAX", "Fórmio", "Plantas fibrosas", 15, "2.0", 50, null, null),
  ramie("RAMIE", "Rami", "Plantas fibrosas", 5, "3.5", 70, null, null),
  sisal("SISAL", "Sisal", "Plantas fibrosas", 5, "3.0", 70, null, "Exigente em magnésio"),
  coffee("COFFEE", "Café", "Plantas industriais", 25, "3.5", 60, null, null),
  sugarcane("SUGARCANE", "Cana-de-açúcar", "Plantas industriais", 30, "3.5", 60, "10", null),
  tea("TEA", "Chá", "Plantas industriais", 25, "1.5", 40, null, null),
  potatoSweetPotato(
    "POTATO_SWEET_POTATO",
    "Batata e batata-doce",
    "Raízes e tubérculos",
    15,
    "2.0",
    60,
    null,
    "Exigentes em magnésio",
  ),
  cassava("CASSAVA", "Mandioca", "Raízes e tubérculos", 30, "1.0", 40, "2", null),
  yam("YAM", "Cará e inhame", "Raízes e tubérculos", 10, "2.5", 60, null, "Exigentes em magnésio"),
  cocoa("COCOA", "Cacau", "Plantas tropicais", 15, "2.0", 50, null, null),
  rubberTree("RUBBER_TREE", "Seringueira", "Plantas tropicais", 25, "1.0", 50, "2", "Usar calcário dolomítico"),
  blackPepper("BLACK_PEPPER", "Pimenta-do-reino", "Plantas tropicais", 5, "3.0", 70, null, null),
  chayoteMelon("CHAYOTE_MELON", "Chuchu e melão", "Hortaliças", 5, "3.5", 80, null, "Exigentes em magnésio"),
  cucurbitsLeafy(
    "CUCURBITS_LEAFY",
    "Abóbora, moranga, pepino, melancia, alface, almeirão e acelga",
    "Hortaliças",
    5,
    "3.0",
    70,
    null,
    "Exigentes em magnésio",
  ),
  chicoryEscarole("CHICORY_ESCAROLE", "Chicória e escarola", "Hortaliças", 5, "3.0", 70, null, null),
  sweetCorn("SWEET_CORN", "Milho verde", "Hortaliças", 10, "2.5", 60, null, null),
  tomatoPeppers(
    "TOMATO_PEPPERS",
    "Tomate, pimentão, pimenta, berinjela e jiló",
    "Hortaliças",
    5,
    "3.0",
    70,
    null,
    "Para tomate utilizar relação Ca/Mg = 1",
  ),
  rootVegetables(
    "ROOT_VEGETABLES",
    "Beterraba, cenoura, mandioquinha, nabo e rabanete",
    "Hortaliças",
    5,
    "3.0",
    65,
    null,
    "Exigentes em magnésio",
  ),
  brassicas(
    "BRASSICAS",
    "Repolho, couve-flor, brócolos e couve",
    "Hortaliças",
    5,
    "3.0",
    70,
    null,
    "Exigentes em magnésio",
  ),
  garlicOnion("GARLIC_ONION", "Alho e cebola", "Hortaliças", 5, "3.0", 70, null, null),
  okraPeaSnapBeanStrawberry(
    "OKRA_PEA_SNAP_BEAN_STRAWBERRY",
    "Quiabo, ervilha, feijão de vagem e morango",
    "Hortaliças",
    5,
    "3.0",
    70,
    null,
    "Exigentes em magnésio",
  ),
  pineapple("PINEAPPLE", "Abacaxizeiro", "Fruteiras de clima tropical", 15, "2.0", 50, null, null),
  banana("BANANA", "Banana", "Fruteiras de clima tropical", 10, "3.0", 70, null, "Utilizar calcário dolomítico"),
  citrus("CITRUS", "Citros", "Fruteiras de clima tropical", 5, "3.0", 70, null, null),
  papaya("PAPAYA", "Mamoeiro", "Fruteiras de clima tropical", 5, "3.5", 80, null, null),
  avocadoMango("AVOCADO_MANGO", "Abacateiro e mangueira", "Fruteiras de clima tropical", 10, "2.5", 60, null, null),
  passionFruitGuava(
    "PASSION_FRUIT_GUAVA",
    "Maracujazeiro e goiabeira",
    "Fruteiras de clima tropical",
    5,
    "3.0",
    70,
    null,
    null,
  ),
  temperateFruits(
    "TEMPERATE_FRUITS",
    "Ameixa, nêspera, pêssego, nectarina, figo, maçã, marmelo, pêra, caqui, macadâmia e pecã",
    "Fruteiras de clima temperado",
    5,
    "3.0",
    70,
    null,
    null,
  ),
  grape("GRAPE", "Videira", "Fruteiras de clima temperado", 5, "3.5", 80, null, null),
  tobacco(
    "TOBACCO",
    "Fumo",
    "Plantas aromáticas e medicinais",
    15,
    "2.0",
    50,
    null,
    "Teor de magnésio mínimo de 0,5 cmolc/dm³",
  ),
  aromaticGrasses(
    "AROMATIC_GRASSES",
    "Gramíneas aromáticas (capim-limão, citronela e palmarosa)",
    "Plantas aromáticas e medicinais",
    25,
    "1.5",
    40,
    null,
    null,
  ),
  mint("MINT", "Menta", "Plantas aromáticas e medicinais", 10, "2.5", 60, null, null),
  pyrethrum("PYRETHRUM", "Piretro", "Plantas aromáticas e medicinais", 10, "2.5", 60, null, null),
  vetiver("VETIVER", "Vetiver", "Plantas aromáticas e medicinais", 10, "2.5", 60, null, null),
  chamomile("CHAMOMILE", "Camomila", "Plantas aromáticas e medicinais", 5, "3.0", 70, null, null),
  medicinalEucalyptus(
    "MEDICINAL_EUCALYPTUS",
    "Eucalipto (aromático e medicinal)",
    "Plantas aromáticas e medicinais",
    30,
    "1.5",
    40,
    null,
    null,
  ),
  fennel("FENNEL", "Funcho", "Plantas aromáticas e medicinais", 15, "2.0", 50, null, null),
  herbaceousOrnamentals(
    "HERBACEOUS_ORNAMENTALS",
    "Ornamentais herbáceas",
    "Plantas ornamentais",
    10,
    "2.5",
    60,
    null,
    null,
  ),
  shrubOrnamentals("SHRUB_ORNAMENTALS", "Ornamentais arbustivas", "Plantas ornamentais", 10, "2.0", 60, null, null),
  treeOrnamentals("TREE_ORNAMENTALS", "Ornamentais arbóreas", "Plantas ornamentais", 15, "2.0", 50, null, null),
  azalea("AZALEA", "Azálea", "Plantas ornamentais", 20, "2.0", 50, "2", null),
  carnation("CARNATION", "Cravo", "Plantas ornamentais", 5, "3.0", 70, null, null),
  gladiolus("GLADIOLUS", "Gladíolos", "Plantas ornamentais", 5, "3.0", 70, null, null),
  rose("ROSE", "Roseira", "Plantas ornamentais", 5, "3.0", 70, null, null),
  chrysanthemum("CHRYSANTHEMUM", "Crisântemo", "Plantas ornamentais", 5, "3.0", 70, null, null),
  lawns("LAWNS", "Gramados", "Plantas ornamentais", 5, "3.0", 70, null, null),
  eucalyptusPlantation(
    "EUCALYPTUS_PLANTATION",
    "Plantios de eucalipto",
    "Plantios florestais",
    45,
    "1.0",
    30,
    null,
    null,
  ),
  pastureLeucaenaAlfalfa(
    "PASTURE_LEUCAENA_ALFALFA",
    "Leucena, soja-perene, alfafa e siratro",
    "Pastagens: leguminosas",
    15,
    "2.5",
    60,
    null,
    _pastureNote,
  ),
  pastureKudzuStylosanthes(
    "PASTURE_KUDZU_STYLOSANTHES",
    "Kudzu, calopogônio, estilosantes, guandu, centrosema, arachis (amendoim "
        "forrageiro) e galáxia",
    "Pastagens: leguminosas",
    25,
    "1",
    40,
    null,
    _pastureNote,
  ),
  pastureElephantGrass(
    "PASTURE_ELEPHANT_GRASS",
    "Capim-elefante (Cameron, Napier, Pennisetum híbrido), coast-cross, tiftons, colonião, "
        "vencedor, centenário, tobiatã, quicuio, pangola e transvala",
    "Pastagens: gramíneas",
    20,
    "2",
    50,
    null,
    _pastureNote,
  ),
  pasturePanicumMarandu(
    "PASTURE_PANICUM_MARANDU",
    "Green-panic, tanzânia, mombaça, braquiarão ou marandu, estrelas e jaraguá",
    "Pastagens: gramíneas",
    25,
    "1.5",
    45,
    null,
    _pastureNote,
  ),
  pastureBrachiariaDecumbens(
    "PASTURE_BRACHIARIA_DECUMBENS",
    "Braquiária IPEAN, braquiária australiana, quicuio-da-amazônia, andropogon, "
        "gordura e grama-batatais",
    "Pastagens: gramíneas",
    30,
    "1",
    40,
    null,
    _pastureNote,
  );

  const LimingCrop(
    this.code,
    this.label,
    this.group,
    this.maxAluminumSaturation,
    this._requiredCalciumMagnesium,
    this.targetBaseSaturation,
    this._maxDosePerApplicationTons,
    this.note,
  );

  final String code;
  final String label;
  final String group;

  /// mt: saturação por Al3+ máxima tolerada, %.
  final int maxAluminumSaturation;
  final String _requiredCalciumMagnesium;

  /// Ve: saturação por bases esperada, %.
  final int targetBaseSaturation;
  final String? _maxDosePerApplicationTons;
  final String? note;

  /// X: Ca+Mg exigido, cmolc/dm3.
  JavaDecimal get requiredCalciumMagnesium => JavaDecimal.parse(_requiredCalciumMagnesium);

  /// "Não utilizar mais de N t/ha de calcário por aplicação"; nulo quando o manual não limita.
  JavaDecimal? get maxDosePerApplicationTons =>
      _maxDosePerApplicationTons == null ? null : JavaDecimal.parse(_maxDosePerApplicationTons);

  static LimingCrop fromCode(String code) =>
      values.firstWhere((c) => c.code == code, orElse: () => throw ArgumentError('Cultura desconhecida: $code'));
}
