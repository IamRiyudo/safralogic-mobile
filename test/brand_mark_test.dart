import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:safralogic_mobile/core/theme/app_colors.dart';
import 'package:safralogic_mobile/core/widgets/page_header.dart';
import 'package:safralogic_mobile/core/widgets/safralogic_symbol.dart';
import 'package:safralogic_mobile/features/auth/brand_mark.dart';

void main() {
  testWidgets('a marca é o símbolo do web (grão com a linha que sobe), não a folha do Lucide', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Column(children: [BrandMark(), BrandTitle()]))));
    expect(find.byType(SafraLogicSymbol), findsNWidgets(2));
    expect(find.byIcon(LucideIcons.leaf), findsNothing);
    expect(find.text('SafraLogic'), findsNWidgets(2));
  });

  test('o desenho segue o favicon do web: grão no topo (12; 2,8) e a linha que sobe termina em (15,6; 10,2)', () async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const px = 96.0; // 4 px por unidade da grade 24x24
    const SafraLogicSymbolPainter(AppColors.marcaSobreEscuro).paint(canvas, const Size(px, px));
    final image = await recorder.endRecording().toImage(px.toInt(), px.toInt());
    final data = (await image.toByteData())!;
    int channel(double x, double y, int c) =>
        data.getUint8(((y * 4).round() * px.toInt() + (x * 4).round()) * 4 + c);

    expect(channel(12, 2.8, 3), greaterThan(200), reason: 'topo do grão');
    expect(channel(15.6, 10.2, 3), greaterThan(200), reason: 'ponta da linha de crescimento');
    expect(channel(2, 2, 3), 0, reason: 'fora do grão não há tinta');
    expect(channel(12, 2.8, 0), closeTo(0x6E, 2), reason: 'cor #6ee7b7 do símbolo sobre escuro');
  });
}
