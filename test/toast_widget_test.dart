import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/core/widgets/app_toast.dart';

/// Tela de origem com barra inferior fixa (botão "Salvar") e um botão que
/// abre a tela de formulário, que pede o aviso depois de um `await` e fecha.
Widget _app({bool reduceMotion = false}) => MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: const _Home(),
    );

class _Home extends StatelessWidget {
  const _Home();

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const _Form())),
                child: const Text('abrir'),
              ),
              TextButton(
                onPressed: () => showToast(context, 'Produtor salvo', description: 'Carla Dias'),
                child: const Text('sucesso'),
              ),
              TextButton(
                onPressed: () => showToast(context, 'Falhou', kind: ToastKind.error),
                child: const Text('erro'),
              ),
              TextButton(
                onPressed: () => showToast(context, 'Atenção', kind: ToastKind.warning),
                child: const Text('aviso'),
              ),
              TextButton(
                onPressed: () => showToast(context, 'Primeira'),
                child: const Text('primeira'),
              ),
              TextButton(
                onPressed: () => showToast(context, 'Segunda'),
                child: const Text('segunda'),
              ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(onPressed: () {}, child: const Text('Salvar')),
          ),
        ),
      );
}

class _Form extends StatelessWidget {
  const _Form();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Formulário')),
        body: Center(
          child: FilledButton(
            onPressed: () async {
              final toast = AppToast.of(context);
              final navigator = Navigator.of(context);
              await Future<void>.delayed(const Duration(milliseconds: 50));
              toast.show('Produtor salvo', description: 'Carla Dias');
              navigator.pop();
            },
            child: const Text('Gravar'),
          ),
        ),
      );
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('o aviso sobrevive ao fechamento da tela que o pediu', (tester) async {
    await tester.pumpWidget(_app());
    await _tap(tester, 'abrir');
    await tester.pumpAndSettle();
    expect(find.text('Formulário'), findsOneWidget);

    await tester.tap(find.text('Gravar'));
    await tester.pump(const Duration(milliseconds: 100)); // o await de 50 ms termina
    await tester.pump(const Duration(seconds: 1)); // a tela fecha
    expect(find.text('Formulário'), findsNothing);
    expect(find.text('abrir'), findsOneWidget);
    expect(find.text('Produtor salvo'), findsOneWidget);
    expect(find.text('Carla Dias'), findsOneWidget);
    expect(find.byIcon(LucideIcons.circleCheck), findsOneWidget);
  });

  testWidgets('cada tipo tem o seu ícone Lucide e o texto, nunca só cor', (tester) async {
    await tester.pumpWidget(_app());

    await _tap(tester, 'sucesso');
    expect(find.byIcon(LucideIcons.circleCheck), findsOneWidget);
    expect(find.text('Produtor salvo'), findsOneWidget);

    await _tap(tester, 'erro');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byIcon(LucideIcons.circleX), findsOneWidget);
    expect(find.text('Falhou'), findsOneWidget);

    await _tap(tester, 'aviso');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byIcon(LucideIcons.triangleAlert), findsOneWidget);
    expect(find.text('Atenção'), findsOneWidget);
  });

  testWidgets('mensagem nova troca a anterior, sem fila', (tester) async {
    await tester.pumpWidget(_app());
    await _tap(tester, 'primeira');
    expect(find.text('Primeira'), findsOneWidget);

    await _tap(tester, 'segunda');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Primeira'), findsNothing);
    expect(find.text('Segunda'), findsOneWidget);

    // Passados os 4 s da segunda, não sobra uma terceira na fila.
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('dura 4 s, como o Sonner do web', (tester) async {
    await tester.pumpWidget(_app());
    await _tap(tester, 'sucesso');
    await tester.pump(const Duration(milliseconds: 3400));
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('fica acima da barra inferior e não cobre o botão fixo', (tester) async {
    await tester.pumpWidget(_app());
    await _tap(tester, 'sucesso');
    await tester.pump(const Duration(milliseconds: 400));

    final toast = tester.getRect(find.byType(SnackBar));
    final button = tester.getRect(find.widgetWithText(FilledButton, 'Salvar'));
    expect(toast.bottom, lessThanOrEqualTo(button.top));
    expect(toast.overlaps(button), isFalse);
    // E o botão continua tocável.
    await tester.tap(find.widgetWithText(FilledButton, 'Salvar'));
  });

  testWidgets('deslizar para o lado dispensa', (tester) async {
    await tester.pumpWidget(_app());
    await _tap(tester, 'sucesso');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SnackBar), findsOneWidget);

    await tester.drag(find.byType(SnackBar), const Offset(500, 0));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('com movimento reduzido aparece já no lugar, sem deslizar', (tester) async {
    await tester.pumpWidget(_app(reduceMotion: true));
    await tester.tap(find.text('sucesso'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    final cedo = tester.getRect(find.byType(SnackBar));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.getRect(find.byType(SnackBar)), cedo);
  });

  testWidgets('com animação normal o aviso desliza até o lugar', (tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('sucesso'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    final cedo = tester.getRect(find.byType(SnackBar));
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.getRect(find.byType(SnackBar)), isNot(cedo));
  });

  testWidgets('o leitor de tela anuncia o tipo e a mensagem', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app());
    await _tap(tester, 'erro');
    await tester.pump(const Duration(milliseconds: 400));

    final node = tester.getSemantics(find.bySemanticsLabel('Erro: Falhou'));
    expect(node.label, 'Erro: Falhou');
    expect(find.bySemanticsLabel('Sucesso: Produtor salvo, Carla Dias'), findsNothing);

    await _tap(tester, 'sucesso');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.bySemanticsLabel('Sucesso: Produtor salvo, Carla Dias'), findsOneWidget);
    semantics.dispose();
  });
}
