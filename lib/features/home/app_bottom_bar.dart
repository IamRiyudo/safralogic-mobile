import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Barra inferior das abas principais.
///
/// Com a fonte grande do sistema, "Agendamento" não cabe no espaço de uma aba
/// e quebrava no meio da palavra. O rótulo cresce com a fonte da pessoa só até
/// o ponto em que a maior palavra ainda cabe no espaço da aba (`clamp`), e a
/// partir dali não passa disso: nenhum texto é cortado nem quebrado.
class AppBottomBar extends StatelessWidget {
  const AppBottomBar({super.key, required this.selectedIndex, required this.onSelected});

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Folga horizontal entre o rótulo e a borda da aba.
  static const _slack = 8.0;

  // Um ícone de traço só nos dois estados: o ativo muda de cor pelo tema
  // (`navigationBarTheme`), como no `Sidebar.tsx`.
  static const _items = [
    (LucideIcons.calendarDays, 'Agendamento'),
    (LucideIcons.landPlot, 'Talhões'),
    (LucideIcons.users, 'Cadastros'),
    (LucideIcons.messageCircle, 'Assistente'),
    (LucideIcons.ellipsis, 'Mais'),
  ];

  /// Maior escala de texto em que a palavra mais larga ainda cabe na aba.
  double _fittingScale(BuildContext context, double slotWidth) {
    final style = Theme.of(context).navigationBarTheme.labelTextStyle?.resolve({}) ??
        Theme.of(context).textTheme.labelMedium;
    var widest = 0.0;
    for (final (_, label) in _items) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      if (painter.width > widest) widest = painter.width;
    }
    return (slotWidth - _slack) / widest;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final media = MediaQuery.of(context);
        final fit = _fittingScale(context, constraints.maxWidth / _items.length);
        return MediaQuery(
          data: media.copyWith(textScaler: media.textScaler.clamp(maxScaleFactor: fit)),
          child: NavigationBar(
            selectedIndex: selectedIndex,
            onDestinationSelected: onSelected,
            destinations: [
              for (final (icon, label) in _items) NavigationDestination(icon: Icon(icon), label: label),
            ],
          ),
        );
      },
    );
  }
}
