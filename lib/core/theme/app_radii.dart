/// Raios do sistema web (`index.css`): cada tipo de elemento tem o seu.
class AppRadii {
  const AppRadii._();

  /// Botão (`rounded-botao`) e selo "Opcional" (`rounded-controle`).
  static const double button = 8;

  /// Campo de texto, no mesmo canto do botão (`--radius-controle`, 8 px do
  /// `index.css` do web: "botão e campo no mesmo canto").
  static const double field = 8;

  /// Superfície, cartão e aviso de tela (`rounded-cartao`).
  static const double surface = 16;

  /// Diálogo e folha (`rounded-modal`).
  static const double modal = 20;

  /// Só para selo de situação, avatar e interruptor (nunca botão).
  static const double pill = 9999;
}
