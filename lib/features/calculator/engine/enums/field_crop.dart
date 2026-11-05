/// Tradução de `FieldCrop.java` (backend): culturas que a calculadora
/// reconhece no cadastro do talhão (texto livre). O reconhecimento é exato
/// depois de tirar acento, caixa, hífen e espaços repetidos; cultura não
/// reconhecida não preenche nada. O ciclo é o da Circular Técnica 32 (50 x
/// argila para anuais, 75 x argila para perenes); nulo nas semiperenes.
library;

import 'units.dart';

enum FieldCrop {
  soybean("SOYBEAN", "Soja", CropCycleType.annual, ["soja"]),
  corn("CORN", "Milho", CropCycleType.annual, [
    "milho",
    "milho grao",
    "milho safrinha",
    "milho silagem",
    "milho para grao",
    "milho para graos",
    "milho para silagem",
  ]),
  wheat("WHEAT", "Trigo", CropCycleType.annual, ["trigo"]),
  bean("BEAN", "Feijão", CropCycleType.annual, ["feijao"]),
  sorghum("SORGHUM", "Sorgo", CropCycleType.annual, ["sorgo"]),
  whiteOat("WHITE_OAT", "Aveia branca", CropCycleType.annual, ["aveia branca"]),
  blackOat("BLACK_OAT", "Aveia preta", CropCycleType.annual, ["aveia preta"]),
  rye("RYE", "Centeio", CropCycleType.annual, ["centeio"]),
  barley("BARLEY", "Cevada", CropCycleType.annual, ["cevada"]),
  uplandRice("UPLAND_RICE", "Arroz de sequeiro", CropCycleType.annual, ["arroz de sequeiro", "arroz sequeiro"]),
  irrigatedRice("IRRIGATED_RICE", "Arroz irrigado", CropCycleType.annual, ["arroz irrigado"]),
  cotton("COTTON", "Algodão", CropCycleType.annual, ["algodao"]),
  sunflower("SUNFLOWER", "Girassol", CropCycleType.annual, ["girassol"]),
  peanut("PEANUT", "Amendoim", CropCycleType.annual, ["amendoim"]),
  canola("CANOLA", "Canola", CropCycleType.annual, ["canola"]),
  tobacco("TOBACCO", "Fumo", CropCycleType.annual, ["fumo", "tabaco"]),
  potato("POTATO", "Batata", CropCycleType.annual, ["batata", "batata inglesa"]),
  tomato("TOMATO", "Tomate", CropCycleType.annual, ["tomate"]),
  sugarcane("SUGARCANE", "Cana-de-açúcar", null, ["cana", "cana de acucar"]),
  cassava("CASSAVA", "Mandioca", null, ["mandioca", "aipim"]),
  coffee("COFFEE", "Café", CropCycleType.perennial, ["cafe"]),
  citrus("CITRUS", "Citros", CropCycleType.perennial, ["citros", "laranja", "laranjeira", "limao", "tangerina"]),
  banana("BANANA", "Banana", CropCycleType.perennial, ["banana", "bananeira"]),
  grape("GRAPE", "Uva", CropCycleType.perennial, ["uva", "videira"]),
  apple("APPLE", "Maçã", CropCycleType.perennial, ["maca", "macieira"]),
  alfalfa("ALFALFA", "Alfafa", CropCycleType.perennial, ["alfafa"]),
  eucalyptus("EUCALYPTUS", "Eucalipto", CropCycleType.perennial, ["eucalipto"]),
  yerbaMate("YERBA_MATE", "Erva-mate", CropCycleType.perennial, ["erva mate"]);

  const FieldCrop(this.code, this.label, this.cycle, this.names);

  final String code;
  final String label;

  /// Ciclo da Circular Técnica 32; nulo nas semiperenes.
  final CropCycleType? cycle;
  final List<String> names;

  static final Map<String, FieldCrop> _byName = _buildIndex();

  static Map<String, FieldCrop> _buildIndex() {
    final index = <String, FieldCrop>{};
    for (final crop in values) {
      for (final name in crop.names) {
        if (index.containsKey(name)) throw StateError('Nome de cultura repetido: $name');
        index[name] = crop;
      }
    }
    return index;
  }

  /// A cultura do texto do cadastro, ou nulo quando não é uma das reconhecidas.
  static FieldCrop? match(String? text) => text == null ? null : _byName[_normalize(text)];

  // Substitui o Normalizer NFD + remoção de marcas do Java: só os acentos do português.
  static const String _accented = 'áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ';
  static const String _plain = 'aaaaaeeeeiiiiooooouuuucnAAAAAEEEEIIIIOOOOOUUUUCN';

  static String _normalize(String text) {
    final buffer = StringBuffer();
    for (final rune in text.runes) {
      final ch = String.fromCharCode(rune);
      final at = _accented.indexOf(ch);
      buffer.write(at >= 0 ? _plain[at] : ch);
    }
    return buffer.toString().toLowerCase().replaceAll('-', ' ').trim().replaceAll(RegExp(r'\s+'), ' ');
  }
}
