import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/core/widgets/form_parts.dart';
import 'package:safralogic_mobile/features/farms/farm_models.dart';
import 'package:safralogic_mobile/features/map/farm_location_page.dart';

import 'support/register_backend.dart';

void main() {
  test('missingStatus diz o nome de cada item que falta', () {
    expect(missingStatus([], 'salvar a fazenda'), 'Tudo pronto para salvar a fazenda.');
    expect(missingStatus(['a UF'], 'salvar a fazenda'), 'Falta 1 item para salvar a fazenda: a UF.');
    expect(
      missingStatus(['o nome', 'a cidade', 'a UF'], 'salvar a fazenda'),
      'Faltam 3 itens para salvar a fazenda: o nome, a cidade e a UF.',
    );
  });

  testWidgets('erro de um campo some quando o valor é corrigido por código (toque no mapa)', (tester) async {
    final controller = TextEditingController();
    final key = GlobalKey<FormState>();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Form(
          key: key,
          child: AppTextField(controller: controller, validator: (v) => v.isEmpty ? 'Digite o valor.' : null),
        ),
      ),
    ));
    key.currentState!.validate();
    await tester.pump();
    expect(find.text('Digite o valor.'), findsOneWidget);

    controller.text = 'ok'; // como o toque no mapa preenche latitude e longitude
    await tester.pump();
    await tester.pump();

    expect(find.text('Digite o valor.'), findsNothing);
  });

  testWidgets('localização: o rodapé diz qual coordenada falta', (tester) async {
    final farm = FarmDetails.fromJson(farmJson(1, 'Boa Vista'));
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: FarmLocationPage(farm: farm)));
    expect(find.text('Faltam 2 itens para salvar a localização: a latitude e a longitude.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '-13,45');
    await tester.pump();
    expect(find.text('Falta 1 item para salvar a localização: a longitude.'), findsOneWidget);
  });
}
