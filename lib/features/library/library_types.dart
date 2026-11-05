/// Tipo de item da Biblioteca Agrícola, com o valor da API e o rótulo do web
/// (`ROTULO_TIPO_BIBLIOTECA`).
enum LibraryType {
  pest('PEST', 'Praga'),
  disease('DISEASE', 'Doença'),
  deficiency('DEFICIENCY', 'Deficiência');

  const LibraryType(this.wire, this.label);

  final String wire;
  final String label;

  static LibraryType? fromWire(Object? value) =>
      values.where((t) => t.wire == value).firstOrNull;
}
