import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/core/widgets/form_parts.dart';
import 'package:safralogic_mobile/features/registers/register_form_layout.dart';

/// Erro do servidor com o botão Salvar embaixo: a tela tem de ir até o erro,
/// senão a pessoa acha que nada aconteceu.
class _Host extends StatefulWidget {
  const _Host();
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  String? _error;

  @override
  Widget build(BuildContext context) {
    return RegisterFormLayout(
      title: 'Teste',
      formKey: _key,
      missingItems: const [],
      purpose: 'salvar',
      saveLabel: 'Salvar teste',
      onSave: () => setState(() => _error = 'O servidor recusou.'),
      saving: false,
      dirty: false,
      discardWhat: 'o cadastro',
      error: _error,
      sections: [
        for (var i = 0; i < 6; i++)
          RegisterSection(
            number: i + 1,
            title: 'Seção $i',
            description: 'Resumo',
            children: [
              labeled(
                'Campo $i',
                AppTextField(
                  controller: i == 5 ? _name : TextEditingController(),
                ),
              ),
              const SizedBox(height: 120),
            ],
          ),
      ],
    );
  }
}

void main() {
  testWidgets('erro do servidor leva a tela até ele', (tester) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light(), home: const _Host()),
    );

    final scroll = find.byType(SingleChildScrollView);
    tester
        .state<ScrollableState>(
          find.descendant(of: scroll, matching: find.byType(Scrollable)).first,
        )
        .position
        .jumpTo(900);
    await tester.pump();

    await tester.tap(find.text('Salvar teste'));
    await tester.pumpAndSettle();

    final erro = find.text('O servidor recusou.');
    expect(erro, findsOneWidget);
    final top = tester.getTopLeft(erro).dy;
    expect(top, greaterThan(0));
    expect(top, lessThan(700));
  });
}
