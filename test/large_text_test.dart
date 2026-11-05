import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/agenda/agenda_widgets.dart';
import 'package:safralogic_mobile/features/home/app_bottom_bar.dart';

import 'support/text_fit.dart';

/// Fonte grande do sistema (1,6x): nenhuma palavra quebra no meio nem é cortada.
void main() {
  setUpAll(loadInter);

  Future<void> pump(WidgetTester tester, Widget child, {required double width, required double scale}) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: child));
    await tester.pump();
  }

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('barra inferior em ${width.toInt()} px, fonte ${scale}x: rótulos inteiros', (tester) async {
        await pump(
          tester,
          Scaffold(bottomNavigationBar: AppBottomBar(selectedIndex: 0, onSelected: (_) {})),
          width: width,
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Agendamento'), findsOneWidget);
        expect(brokenWords(tester), isEmpty);
      });

      testWidgets('resumo da agenda em ${width.toInt()} px, fonte ${scale}x: palavras inteiras', (tester) async {
        await pump(
          tester,
          const Scaffold(
            body: SingleChildScrollView(
              child: AgendaSummary(forToday: 3, next7Days: 12, overdue: 2, pending: 40),
            ),
          ),
          width: width,
          scale: scale,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Atrasadas'), findsOneWidget);
        expect(brokenWords(tester), isEmpty);
      });
    }
  }
}
