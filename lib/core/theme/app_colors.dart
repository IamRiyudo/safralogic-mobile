import 'package:flutter/material.dart';

/// Cores do sistema web (DESIGN.md do safralogic-frontend).
class AppColors {
  const AppColors._();

  static const fundo = Color(0xFFF5F7F5);
  static const texto = Color(0xFF171C18);
  static const cartao = Color(0xFFFFFFFF);
  static const apoio = Color(0xFFEDF1EE);

  /// `muted/60` do web sobre o cartão branco: faixa de título de seção e de abas.
  static const apoio60 = Color(0xFFF4F7F5);

  /// `muted/50` do web sobre o cartão branco: cabeçalho de grupo dentro de lista.
  static const apoio50 = Color(0xFFF6F8F7);
  static const textoSecundario = Color(0xFF565D57);
  static const divisoria = Color(0xFFDCE1DD);
  static const bordaDeCampo = Color(0xFF878E88);

  static const marca = Color(0xFF047857);
  static const marcaEscura = Color(0xFF065F46);
  static const marcaClara = Color(0xFFE5F9EE);
  static const selecao = Color(0xFFC7EFD9);

  // Estados: o texto do selo e do aviso usa o tom `Forte` sobre o `Claro`.
  static const sucesso = Color(0xFF15803D);
  static const sucessoForte = Color(0xFF166534);
  static const sucessoClaro = Color(0xFFE2F9E6);
  static const alerta = Color(0xFFB25000);
  static const alertaForte = Color(0xFF92400E);
  static const alertaClaro = Color(0xFFFFEFD7);
  static const erro = Color(0xFFC4001A);
  static const erroForte = Color(0xFF991B1B);
  static const erroClaro = Color(0xFFFFEDEB);

  // Cor de cada tipo de operação (ponto de categoria, nunca fundo de texto).
  static const opPlanting = Color(0xFF059669);
  static const opHarvesting = Color(0xFFD97706);
  static const opSpraying = Color(0xFF0284C7);
  static const opFertilizing = Color(0xFF7C3AED);
  static const opLiming = Color(0xFFE11D48);
  static const opOther = Color(0xFF64748B);

  static const moldura = Color(0xFF0D3B2A);
  static const molduraTextoSecundario = Color(0xFFC3D3CB);

  /// Item ativo da navegação (`sidebar-selecionado` do web).
  static const molduraSelecionado = Color(0xFF1D5640);
  static const marcaSobreEscuro = Color(0xFF6EE7B7);

  /// Borda e hover da moldura (`sidebar-border` e `sidebar-hover` do web).
  static const molduraBorda = Color(0xFF24503F);
  static const molduraHover = Color(0xFF164A36);

  /// Véu atrás de diálogo e folha: `veu-modal` do web, o verde da moldura a 55%.
  static const scrim = Color(0x8C0D3B2A);
  static const scrimFolha = scrim;

  /// Fundo da abertura e do login: `bg-sidebar` do web (o login usa a moldura).
  static const fundoAbertura = moldura;

  /// Visor (`visor-*` do web): leitura sobre fundo verde bem escuro.
  static const visor = Color(0xFF0B2E22);
  static const visorTextoSecundario = Color(0xFFA7F3D0);
  static const visorDestaque = Color(0xFF6EE7B7);
  static const visorAlerta = Color(0xFFFCD34D);

  /// Fita de aviso (`fita` e `fita-borda` do web).
  static const fita = Color(0xFFFFFFFF);
  static const fitaBorda = Color(0xFFE2E8F0);
}
