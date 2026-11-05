import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/list_rows.dart';
import '../../core/widgets/surface.dart';

/// Bloco de uma tela de detalhe: uma [Surface] com faixa de título que responde
/// a uma pergunta da pessoa ("Onde", "Quando", "O que foi visto"), como as
/// seções do formulário do web, sem o número (aqui só se lê). Com [padded]
/// falso o conteúdo vai até a borda, para listas de linhas ([RowList]).
class DetailGroup extends StatelessWidget {
  const DetailGroup({
    super.key,
    required this.title,
    required this.children,
    this.trailing,
    this.padded = true,
  });

  final String title;
  final List<Widget> children;

  /// À direita do título, normalmente a contagem.
  final Widget? trailing;
  final bool padded;

  @override
  Widget build(BuildContext context) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
    return Surface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SurfaceTitle(title, trailing: trailing),
          if (padded)
            Padding(padding: const EdgeInsets.all(16), child: body)
          else
            body,
        ],
      ),
    );
  }
}

/// Contagem em cinza para a faixa de título ([DetailGroup.trailing]).
class DetailCount extends StatelessWidget {
  const DetailCount(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Text(
      '$count',
      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
        color: AppColors.textoSecundario,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// Os campos de [entries] que têm valor, cada um numa [DetailLine]. Campo
/// vazio sai da lista (o web omite em vez de mostrar travessão). Lista vazia
/// significa que o bloco inteiro não deve aparecer.
List<Widget> detailLines(List<(String, String?)> entries) => [
  for (final (label, value) in entries)
    if (value != null && value.trim().isNotEmpty)
      DetailLine(label: label, value: value.trim()),
];

/// Texto longo (diagnóstico, atividades...) com o nome em cima. Some se vazio.
class DetailText extends StatelessWidget {
  const DetailText(this.label, this.text, {super.key});

  final String label;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final t = text?.trim();
    if (t == null || t.isEmpty) return const SizedBox.shrink();
    final texts = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: texts.labelMedium?.copyWith(
              color: AppColors.textoSecundario,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 2),
          Text(t, style: texts.bodyLarge),
        ],
      ),
    );
  }
}

bool hasText(String? s) => s != null && s.trim().isNotEmpty;
