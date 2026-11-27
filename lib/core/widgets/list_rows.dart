import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_colors.dart';
import 'word_fit_text.dart';

/// Linha de lista do web (`px-4 py-3`, 44 px no mínimo): o que identifica em
/// cima, o que diferencia embaixo, selos em [meta], seta à direita quando
/// toca. Vá dentro de uma [Surface], separadas por [RowList].
class ListRow extends StatelessWidget {
  const ListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.meta,
    this.trailing,
    this.onTap,
  });

  /// Quem ou o quê (`text-corpo` medium).
  final String title;

  /// Um dado de apoio (`text-meta`, cinza). Sem ponto médio: use vírgula.
  final String? subtitle;

  /// Antes do texto: hora, ponto de categoria ou ícone cinza de 16 px.
  final Widget? leading;

  /// Abaixo do texto, normalmente um [StatusBadge].
  final Widget? meta;

  /// Antes da seta, à direita.
  final Widget? trailing;

  /// Com valor, a linha vira botão e mostra a seta `chevronRight`.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    final sub = subtitle;
    final end = trailing;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  WordFitText(
                    title,
                    style: texts.titleMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (sub != null)
                    WordFitText(
                      sub,
                      style: texts.bodySmall?.copyWith(
                        color: AppColors.textoSecundario,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  if (meta != null) ...[const SizedBox(height: 4), meta!],
                ],
              ),
            ),
            if (end != null) ...[const SizedBox(width: 12), end],
            if (onTap != null) ...[
              const SizedBox(width: 12),
              const Icon(
                LucideIcons.chevronRight,
                size: 16,
                color: AppColors.textoSecundario,
              ),
            ],
          ],
        ),
      ),
    );
    if (onTap == null) return row;
    return InkWell(onTap: onTap, child: row);
  }
}

/// Empilha linhas com filete de 1 px entre elas (`divide-y`), sem filete no fim.
class RowList extends StatelessWidget {
  const RowList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const Divider(),
          children[i],
        ],
      ],
    );
  }
}

/// Cabeçalho de grupo dentro de uma lista (o dia, a fazenda): `muted/50`,
/// `text-meta` medium cinza, `px-4 py-1.5`.
class GroupHeader extends StatelessWidget {
  const GroupHeader(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Container(
        width: double.infinity,
        color: AppColors.apoio50,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Text(
          text,
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(color: AppColors.textoSecundario),
        ),
      ),
    );
  }
}

/// Um dado por linha, com nome (`Dado` do web, medido em 390 px): rótulo 13/24
/// cinza numa coluna fixa de 136 px (8,5 rem), 12 px de vão e o valor 15/24
/// medium ao lado; abaixo de 360 px o rótulo sobe para cima do valor, com 2 px
/// de vão. 8 px de respiro em cima e embaixo (16 entre duas linhas). Valor nulo
/// ou vazio não desenha nada, como o web, que omite o campo sem dado.
class DetailLine extends StatelessWidget {
  const DetailLine({
    super.key,
    required this.label,
    required this.value,
    this.note,
  }) : child = null;

  /// Valor que não é só texto (uma escolha, um selo): ocupa o lugar do valor.
  const DetailLine.child({
    super.key,
    required this.label,
    required Widget this.child,
  }) : value = null,
       note = null;

  final String label;
  final String? value;
  final Widget? child;

  /// Texto de apoio embaixo do valor (de onde veio o número).
  final String? note;

  @override
  Widget build(BuildContext context) {
    final text = value;
    if (child == null && (text == null || text.isEmpty)) {
      return const SizedBox.shrink();
    }
    final texts = Theme.of(context).textTheme;
    final labelWidget = Text(
      label,
      style: texts.bodySmall?.copyWith(
        color: AppColors.textoSecundario,
        height: 24 / 13,
      ),
    );
    final noteText = note;
    final valueWidget =
        child ??
        (noteText == null
            ? Text(text!, style: texts.titleMedium)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text!, style: texts.titleMedium),
                  Text(
                    noteText,
                    style: texts.bodySmall?.copyWith(
                      color: AppColors.textoSecundario,
                    ),
                  ),
                ],
              ));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Builder(
        builder: (context) {
          // O web empilha pela largura da tela (min-[360px]), não pela da caixa.
          if (MediaQuery.sizeOf(context).width < 360) {
            // Largura cheia: sem ela, a coluna encolhe e uma Column pai
            // centralizada leva o rótulo e o valor para o meio da ficha.
            return SizedBox(
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [labelWidget, const SizedBox(height: 2), valueWidget],
              ),
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 136, child: labelWidget),
              const SizedBox(width: 12),
              Expanded(child: valueWidget),
            ],
          );
        },
      ),
    );
  }
}

/// Número de resumo (`Indicador` do web): rótulo `text-meta` e valor grande,
/// em `text-titulo` (28/34) ou, com [large], `text-numero` (40/40). [danger]
/// pinta o valor de vermelho forte para o que pede atenção.
class Metric extends StatelessWidget {
  const Metric({
    super.key,
    required this.label,
    required this.value,
    this.large = false,
    this.danger = false,
  });

  final String label;
  final String value;
  final bool large;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final texts = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: texts.bodySmall?.copyWith(color: AppColors.textoSecundario),
        ),
        Text(
          value,
          style: (large ? texts.displaySmall : texts.headlineMedium)?.copyWith(
            color: danger ? AppColors.erroForte : AppColors.texto,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
