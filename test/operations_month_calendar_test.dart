import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:safralogic_mobile/core/theme/app_colors.dart';
import 'package:safralogic_mobile/core/theme/app_radii.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/agenda/models.dart';
import 'package:safralogic_mobile/features/operations/agenda_month_view.dart';
import 'package:safralogic_mobile/features/operations/month_calendar.dart';

Operation op(int id, DateTime date, {String? time = '07:30:00', bool pending = true}) => Operation(
  id: id,
  fieldId: 1,
  type: OperationType.spraying,
  pending: pending,
  date: date,
  time: time,
);

void main() {
  final today = DateTime(2026, 11, 5);

  Future<void> open(
    WidgetTester tester,
    List<Operation> ops, {
    double width = 390,
    DateTime? month,
    List<DateTime>? scheduled,
    List<Operation>? opened,
    ValueNotifier<DateTime>? selected,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final sel = selected ?? ValueNotifier(today);
    var visible = month ?? DateTime(2026, 11);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ValueListenableBuilder<DateTime>(
              valueListenable: sel,
              builder: (context, day, _) => ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  AgendaMonthView(
                    month: visible,
                    selected: day,
                    today: today,
                    operations: ops,
                    placeOf: (_) => 'Talhão 7, Fazenda Boa Vista',
                    fieldNameOf: (_) => 'Talhão 7',
                    onSelect: (d) => sel.value = d,
                    onMonthChanged: (m) => setState(() => visible = m),
                    onOpen: (o) => opened?.add(o),
                    onSchedule: (d) => scheduled?.add(d),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('deslizar para o lado troca o mês, nos dois sentidos', (tester) async {
    await open(tester, const []);
    expect(find.text('Novembro de 2026'), findsOneWidget);

    await tester.fling(find.text('15'), const Offset(-300, 0), 800);
    await tester.pumpAndSettle();
    expect(find.text('Dezembro de 2026'), findsOneWidget);

    await tester.fling(find.text('15'), const Offset(300, 0), 800);
    await tester.pumpAndSettle();
    expect(find.text('Novembro de 2026'), findsOneWidget);
  });

  testWidgets('selecionado é a célula inteira em verde, sem círculo, e hoje leva a palavra Hoje', (tester) async {
    final sel = ValueNotifier(DateTime(2026, 11, 12));
    await open(tester, const [], selected: sel);

    Text day(String n) => tester.widget<Text>(find.text(n));
    expect(day('12').style?.color, Colors.white);
    expect(day('5').style?.color, AppColors.marca);
    expect(day('5').style?.fontWeight, FontWeight.w600);
    expect(find.text('Hoje'), findsOneWidget); // hoje sem operação e sem seleção

    // Nenhum dia desenha círculo: o verde é um retângulo de raio de botão.
    final decorations = tester
        .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
        .map((c) => c.decoration)
        .whereType<BoxDecoration>();
    expect(decorations.where((d) => d.shape == BoxShape.circle), isEmpty);
    final filled = decorations.where((d) => d.color == AppColors.marca).toList();
    expect(filled, hasLength(1));
    expect(filled.single.borderRadius, BorderRadius.circular(AppRadii.button));

    // A célula verde preenche a coluna da grade (menos 1 px de vão de cada lado).
    final cell = find.ancestor(of: find.text('12'), matching: find.byType(AnimatedContainer)).first;
    expect(tester.getSize(cell).height, 44);
  });

  testWidgets('hoje selecionado também vira célula verde e a contagem vence a palavra Hoje', (tester) async {
    await open(tester, [op(1, DateTime(2026, 11, 5))]);
    expect(tester.widget<Text>(find.text('5')).style?.color, Colors.white);
    expect(find.text('Hoje'), findsNothing);
    final cell = find.ancestor(of: find.text('5'), matching: find.byType(InkWell)).first;
    final count = find.descendant(of: cell, matching: find.text('1'));
    expect(tester.widget<Text>(count).style?.color, Colors.white);
  });

  testWidgets('dia atrasado leva ícone e a palavra atrasadas no nome acessível', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, [
      op(1, DateTime(2026, 11, 3)),
      op(2, DateTime(2026, 11, 3), pending: false),
      op(3, DateTime(2026, 11, 4), pending: false),
    ]);
    expect(find.bySemanticsLabel('terça-feira, 3 de novembro, 2 operações, 1 atrasada'), findsOneWidget);
    // Concluída sozinha não é atraso.
    expect(find.bySemanticsLabel('quarta-feira, 4 de novembro, 1 operação'), findsOneWidget);
    expect(find.byIcon(LucideIcons.triangleAlert), findsOneWidget);
    final cell = find.ancestor(of: find.text('3'), matching: find.byType(InkWell)).first;
    final count = tester.widget<Text>(find.descendant(of: cell, matching: find.text('2')));
    expect(count.style?.color, AppColors.alertaForte);
    handle.dispose();
  });

  testWidgets('dia com operação mostra a contagem em texto e o nome acessível', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, [op(1, DateTime(2026, 11, 5)), op(2, DateTime(2026, 11, 5)), op(3, DateTime(2026, 11, 12))]);

    expect(find.text('2'), findsWidgets);
    expect(
      find.bySemanticsLabel('quinta-feira, 5 de novembro, hoje, 2 operações'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('quinta-feira, 12 de novembro, 1 operação'), findsOneWidget);
    expect(find.bySemanticsLabel('sexta-feira, 6 de novembro, sem operações'), findsOneWidget);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('dia vazio mostra vazio e o botão agenda com a data tocada', (tester) async {
    final scheduled = <DateTime>[];
    await open(tester, const [], scheduled: scheduled);
    expect(find.textContaining('Hoje, 5 de novembro', findRichText: true), findsOneWidget);
    expect(find.text('Nenhuma operação neste dia.'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('sábado, 14 de novembro, sem operações'));
    await tester.pump();
    expect(find.textContaining('Sábado, 14 de novembro', findRichText: true), findsOneWidget);

    await tester.tap(find.text('Agendar neste dia'));
    expect(scheduled, [DateTime(2026, 11, 14)]);
  });

  testWidgets('tocar no dia lista as operações em ordem de hora e abre a tocada', (tester) async {
    final opened = <Operation>[];
    await open(
      tester,
      [op(1, DateTime(2026, 11, 12), time: '08:00:00'), op(2, DateTime(2026, 11, 12), time: '06:00:00', pending: false)],
      opened: opened,
    );
    await tester.tap(find.bySemanticsLabel('quinta-feira, 12 de novembro, 2 operações'));
    await tester.pump();
    expect(find.textContaining('Quinta-feira, 12 de novembro', findRichText: true), findsOneWidget);
    expect(find.text('Concluída'), findsOneWidget);
    final first = tester.getTopLeft(find.text('06:00')).dy;
    final second = tester.getTopLeft(find.text('08:00')).dy;
    expect(first, lessThan(second));

    await tester.tap(find.text('08:00'));
    expect(opened.single.id, 1);
  });

  testWidgets('botões de mês trocam o título, atravessam o ano e têm 44 px', (tester) async {
    await open(tester, const [], month: DateTime(2026, 12));
    expect(find.text('Dezembro de 2026'), findsOneWidget);
    final next = find.byTooltip('Próximo mês');
    expect(tester.getSize(next).width, greaterThanOrEqualTo(44));
    expect(tester.getSize(next).height, greaterThanOrEqualTo(44));
    await tester.tap(next);
    await tester.pump();
    expect(find.text('Janeiro de 2027'), findsOneWidget);
    await tester.tap(find.byTooltip('Mês anterior'));
    await tester.pump();
    await tester.tap(find.byTooltip('Mês anterior'));
    await tester.pump();
    expect(find.text('Novembro de 2026'), findsOneWidget);
    expect(find.text('Ir para hoje'), findsNothing); // selecionado é hoje e o mês é o de hoje
  });

  testWidgets('Ir para hoje volta ao dia e ao mês de hoje', (tester) async {
    await open(tester, const [], month: DateTime(2027, 3));
    await tester.tap(find.text('Ir para hoje'));
    await tester.pump();
    expect(find.textContaining('Hoje, 5 de novembro', findRichText: true), findsOneWidget);
  });

  for (final m in [DateTime(2026, 2), DateTime(2028, 2), DateTime(2026, 4), DateTime(2026, 12)]) {
    for (final width in [320.0, 390.0]) {
      testWidgets('mês ${m.month}/${m.year} com muitos itens em ${width.toInt()} px sem estouro', (tester) async {
        final days = DateUtils.getDaysInMonth(m.year, m.month);
        final ops = [
          for (var d = 1; d <= days; d++)
            for (var i = 0; i < (d == 10 ? 120 : (d % 3)); i++) op(d * 1000 + i, DateTime(m.year, m.month, d)),
        ];
        await open(tester, ops, width: width, month: m);
        expect(find.text('99+'), findsOneWidget);
        expect(tester.takeException(), isNull);
        // Altura do dia: 44 + 1 + 1 de margem = 46 px.
        final cell = find.bySemanticsLabel(RegExp(r', 10 de'));
        expect(cell, findsOneWidget);
        expect(tester.getSize(find.ancestor(of: find.text('99+'), matching: find.byType(InkWell)).first).height, 44);
        // Nenhum dia passa da borda da tela.
        final box = tester.getRect(find.byType(MonthCalendar));
        expect(box.right, lessThanOrEqualTo(width));
        // Em 320 px o dia tem ~41 px de largura (7 colunas); 44 px só cabe de ~360 px.
        final w = tester.getSize(find.ancestor(of: find.text('99+'), matching: find.byType(InkWell)).first).width;
        if (width >= 390) expect(w, greaterThanOrEqualTo(44));
      });
    }
  }

  testWidgets('WeekStrip mostra domingo a sábado com contagem e avisa o dia tocado', (tester) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tapped = <DateTime>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: WeekStrip(
            today: today,
            countOf: (d) => d.day == 7 ? 9 : 0,
            onSelect: tapped.add,
          ),
        ),
      ),
    );
    expect(find.text('9'), findsOneWidget);
    expect(find.text('1'), findsOneWidget); // domingo 1º
    expect(find.text('7'), findsOneWidget); // sábado 7
    await tester.tap(find.text('9'));
    expect(tapped.single, DateTime(2026, 11, 7));
    expect(tester.takeException(), isNull);
  });
  group('tela larga (600 px ou mais) escreve as operações dentro do dia, como o web', () {
    testWidgets(
      'hora curta, talhão e visto na feita; no celular só a contagem',
      (tester) async {
        final ops = [
          op(1, DateTime(2026, 11, 9), time: '14:00:00'),
          op(2, DateTime(2026, 11, 9), time: null, pending: false),
        ];
        await open(tester, ops, width: 1280);
        expect(find.text('14:00 Talhão 7'), findsOneWidget);
        expect(find.text('Talhão 7'), findsOneWidget);
        expect(find.byIcon(LucideIcons.check), findsOneWidget);
        expect(tester.takeException(), isNull);

        await open(tester, ops, width: 390);
        expect(find.text('14:00 Talhão 7'), findsNothing);
        expect(find.text('2'), findsWidgets);
      },
    );

    testWidgets('mais de 3 no dia mostra 2 e "+N", sem estourar a célula', (
      tester,
    ) async {
      final ops = [
        for (var i = 0; i < 7; i++)
          op(i, DateTime(2026, 11, 9), time: '0$i:00:00'),
      ];
      await open(tester, ops, width: 1280);
      expect(find.text('+5'), findsOneWidget);
      // O dia 9 não está selecionado: só as 2 linhas dentro dele aparecem.
      expect(find.textContaining('Talhão 7'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    for (final width in [600.0, 768.0, 1024.0, 1280.0]) {
      testWidgets(
        '${width.toInt()} px: mês cheio sem estouro e tocar no dia seleciona',
        (tester) async {
          final ops = [
            for (var d = 1; d <= 30; d++)
              for (var i = 0; i < d % 5; i++)
                op(d * 100 + i, DateTime(2026, 11, d), time: '1$i:30:00'),
          ];
          final sel = ValueNotifier(today);
          await open(tester, ops, width: width, selected: sel);
          expect(tester.takeException(), isNull);
          expect(
            tester.getRect(find.byType(MonthCalendar)).right,
            lessThanOrEqualTo(width),
          );
          await tester.tap(find.bySemanticsLabel(RegExp(r', 12 de novembro')));
          await tester.pump();
          expect(sel.value, DateTime(2026, 11, 12));
        },
      );
    }
  });
}
