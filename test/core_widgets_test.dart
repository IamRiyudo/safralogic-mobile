import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:safralogic_mobile/core/theme/app_radii.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/core/widgets/app_alert.dart';
import 'package:safralogic_mobile/core/widgets/confirm_dialog.dart';
import 'package:safralogic_mobile/core/widgets/form_parts.dart';
import 'package:safralogic_mobile/core/widgets/list_rows.dart';
import 'package:safralogic_mobile/core/widgets/status_badge.dart';
import 'package:safralogic_mobile/core/widgets/surface.dart';

/// Medidas do tema e das peças compartilhadas, que as telas vão reaproveitar.
void main() {
  Future<void> pump(WidgetTester tester, Widget child) {
    return tester.pumpWidget(
      MaterialApp(theme: AppTheme.light(), home: Scaffold(body: SingleChildScrollView(child: child))),
    );
  }

  test('escala de texto: espaçamento zero fora dos quatro tamanhos maiores', () {
    final t = AppTheme.textTheme();
    for (final style in [t.bodyLarge, t.bodyMedium, t.bodySmall, t.labelLarge, t.labelMedium, t.labelSmall, t.titleMedium, t.titleSmall]) {
      expect(style!.letterSpacing, 0);
    }
    expect(t.headlineMedium!.fontSize, 28);
    expect(t.headlineMedium!.height! * 28, closeTo(34, 0.001));
    expect(t.bodyLarge!.height! * 15, closeTo(24, 0.001));
  });

  test('raio do campo é o do web (--radius-controle, 8 px), igual ao do botão', () {
    expect(AppRadii.field, 8);
    final border = AppTheme.light().inputDecorationTheme.border as OutlineInputBorder;
    expect(border.borderRadius, BorderRadius.circular(8));
  });

  testWidgets('botão principal 48, secundário 44', (tester) async {
    await pump(tester, Column(children: [
      FilledButton(onPressed: () {}, child: const Text('Salvar')),
      OutlinedButton(onPressed: () {}, child: const Text('Cancelar')),
    ]));
    expect(tester.getSize(find.byType(FilledButton)).height, 48);
    // O botão desenhado tem 44; o alvo de toque (padded) segue em 48.
    final drawn = find.descendant(of: find.byType(OutlinedButton), matching: find.byType(Material));
    expect(tester.getSize(drawn.first).height, 44);
    expect(tester.getSize(find.byType(OutlinedButton)).height, 48);
  });

  testWidgets('AppTextField: 44 de altura, 96 no texto longo', (tester) async {
    final controller = TextEditingController();
    await pump(tester, Column(children: [
      AppTextField(controller: controller),
      AppTextField(controller: controller, multiline: true),
    ]));
    expect(tester.getSize(find.byType(TextField).at(0)).height, 44);
    expect(tester.getSize(find.byType(TextField).at(1)).height, 96);
  });

  testWidgets('AppTextField mostra o erro em texto e ícone', (tester) async {
    final controller = TextEditingController();
    final key = GlobalKey<FormState>();
    await pump(tester, Form(key: key, child: AppTextField(controller: controller, validator: (v) => v.isEmpty ? 'Informe o título' : null)));
    key.currentState!.validate();
    await tester.pump();
    expect(find.text('Informe o título'), findsOneWidget);
    expect(find.byIcon(LucideIcons.circleAlert), findsOneWidget);
  });

  testWidgets('FieldBox tem 44 de altura', (tester) async {
    await pump(tester, FieldBox(text: '05/11/2026', onTap: () {}, icon: LucideIcons.calendar));
    expect(tester.getSize(find.byType(FieldBox)).height, 44);
  });

  testWidgets('ListRow com toque mostra a seta e passa de 44', (tester) async {
    var taps = 0;
    await pump(tester, Surface(child: ListRow(title: 'Talhão 3', subtitle: 'Soja', onTap: () => taps++)));
    expect(find.byIcon(LucideIcons.chevronRight), findsOneWidget);
    expect(tester.getSize(find.byType(ListRow)).height, greaterThanOrEqualTo(44));
    await tester.tap(find.text('Talhão 3'));
    expect(taps, 1);
  });

  testWidgets('DetailLine some sem valor e empilha em tela estreita', (tester) async {
    await pump(tester, const Column(children: [
      DetailLine(label: 'Produto', value: null),
      DetailLine(label: 'Área', value: '12 ha'),
    ]));
    expect(find.text('Produto'), findsNothing);
    expect(find.text('Área'), findsOneWidget);
    // O web empilha pela largura da tela (min-[360px]), então a tela é que estreita.
    tester.view.physicalSize = const Size(300, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: SizedBox(width: 300, child: DetailLine(label: 'Área', value: '12 ha'))),
    ));
    expect(tester.getTopLeft(find.text('12 ha')).dy, greaterThan(tester.getTopLeft(find.text('Área')).dy));
  });

  testWidgets('DetailLine estreito fica alinhado à esquerda mesmo dentro de Column centralizada', (tester) async {
    tester.view.physicalSize = const Size(300, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(
        body: SizedBox(
          width: 300,
          child: Column(children: [
            DetailLine(label: 'Data', value: '12/11/2026'),
            DetailLine(label: 'Fazenda', value: 'Fazenda Boa Vista, setor norte'),
          ]),
        ),
      ),
    ));
    // Rótulo e valor começam na borda esquerda, um por linha.
    expect(tester.getTopLeft(find.text('Data')).dx, 0);
    expect(tester.getTopLeft(find.text('12/11/2026')).dx, 0);
    expect(tester.getTopLeft(find.text('Fazenda')).dx, 0);
    expect(tester.getTopLeft(find.text('Fazenda Boa Vista, setor norte')).dx, 0);
  });

  testWidgets('StatusBadge escreve o estado', (tester) async {
    await pump(tester, const StatusBadge('Pendente', tone: BadgeTone.warning));
    expect(find.text('Pendente'), findsOneWidget);
  });

  testWidgets('AppAlert chama a ação', (tester) async {
    var retried = false;
    await pump(tester, AppAlert(message: 'Sem conexão.', actionLabel: 'Tentar de novo', onAction: () => retried = true));
    await tester.tap(find.text('Tentar de novo'));
    expect(retried, isTrue);
  });

  testWidgets('confirmação devolve true ao confirmar e false ao cancelar', (tester) async {
    bool? result;
    await pump(tester, Builder(builder: (context) => TextButton(
          onPressed: () async => result = await showConfirmDialog(context, title: 'Descartar?', message: 'Some do celular.', confirmLabel: 'Descartar', destructive: true),
          child: const Text('abrir'),
        )));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.widgetWithText(FilledButton, 'Descartar')).height, 48);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Descartar'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });
}
