import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/assistant/assistant_links.dart';
import 'package:safralogic_mobile/features/field/field_page.dart';
import 'package:safralogic_mobile/features/producers/producer_page.dart';

void main() {
  Widget build(WidgetBuilder builder) => builder(_FakeContext());

  test('o link do talhão abre a ficha do talhão na aba que o portal pediu', () {
    final page = build(pageForLink('/talhoes/7?aba=operacoes')!) as FieldPage;

    expect(page.fieldId, 7);
    expect(page.portalTab, 'operacoes');
  });

  test('o link do produtor abre a ficha do produtor', () {
    final page = build(pageForLink('/produtores/3')!) as ProducerPage;

    expect(page.producerId, 3);
  });

  test('link sem tela no app, malformado ou ausente fica sem Abrir', () {
    expect(pageForLink(null), isNull);
    expect(pageForLink('/operacoes/3'), isNull);
    expect(pageForLink('/talhoes/abc'), isNull);
    expect(pageForLink('/talhoes'), isNull);
    expect(pageForLink('/talhoes/7/visitas'), isNull);
  });
}

class _FakeContext extends Fake implements BuildContext {}
