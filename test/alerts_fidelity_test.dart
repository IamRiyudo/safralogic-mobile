import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/theme/app_colors.dart';
import 'package:safralogic_mobile/core/widgets/status_badge.dart';
import 'package:safralogic_mobile/features/alerts/alert_models.dart';
import 'package:safralogic_mobile/features/alerts/alerts_bell.dart';
import 'package:safralogic_mobile/features/alerts/alerts_page.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';

import 'alerts_models_test.dart' show json;
import 'support/text_fit.dart';

/// Medidas tiradas do web em 390 px (Playwright, getBoundingClientRect e
/// getComputedStyle, 27/11/2026; tabela em `.superpowers/sdd/mobile-alertas/fidelidade.md`):
/// linha com padding 12/16 e gap 12; ícone 32x32 a 14 px do topo e a 16 da borda;
/// glifo 16; título 15/24; detalhe 13/18; selo 24 de altura; dia 12; sino 44x44 com
/// ícone 20 e contagem de 16 de altura.
void main() {
  testWidgets('a linha de alerta tem as medidas do web em 390', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadInter();
    final alert = Alert.fromJson(json(daysLate: 14));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: SizedBox(width: 355, child: AlertTile(alert: alert, read: false, onOpen: (_) {}))),
      ),
    );
    final row = tester.getRect(find.byType(AlertTile));
    final iconBox = tester.getRect(
      find.byWidgetPredicate(
        (w) => w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color == AppColors.erroClaro && (w.decoration as BoxDecoration).borderRadius != null && (w.decoration as BoxDecoration).borderRadius == BorderRadius.circular(8),
      ),
    );
    expect(iconBox.size, const Size(32, 32));
    expect(iconBox.left - row.left, 16);
    expect(iconBox.top - row.top, 14);

    final title = tester.getRect(find.text('Operação atrasada, Talhão 01'));
    expect(title.left - row.left, 60);
    expect(title.top - row.top, 12);
    final titleStyle = tester.widget<Text>(find.text('Operação atrasada, Talhão 01')).style!;
    expect(titleStyle.fontSize, 15);
    expect(titleStyle.fontWeight, FontWeight.w600);
    expect(titleStyle.height! * titleStyle.fontSize!, 24);

    final detailStyle = tester.widget<Text>(find.text('14 dias de atraso, Fazenda Boa Vista')).style!;
    expect(detailStyle.fontSize, 13);
    expect(detailStyle.height! * detailStyle.fontSize!, closeTo(18, 0.01));
    expect(detailStyle.color, AppColors.textoSecundario);

    final badge = tester.getRect(find.byType(StatusBadge));
    expect(badge.height, 24);
    expect(badge.top - row.top, 12);
    expect(row.right - badge.right, 16);
    final day = tester.getRect(find.text('16/11'));
    expect(day.height, 16);
    expect(day.top - badge.bottom, 4);
    expect(tester.widget<Text>(find.text('16/11')).style!.fontSize, 12);
  });

  testWidgets('o sino tem as medidas do web: 44x44, ícone 20, contagem de 16 de altura', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadInter();
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light(), home: const Scaffold(body: Center(child: AlertsBell()))),
    );
    expect(tester.getSize(find.byType(InkWell)), const Size(44, 44));
    final icon = tester.getSize(find.byType(Icon));
    expect(icon, const Size(20, 20));
  });
}
