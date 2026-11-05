import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/sync/engine/three_way_merge.dart';

void main() {
  test('campos diferentes se juntam sozinhos', () {
    final r = threeWayMerge(
      base: {'whatsapp': '1', 'email': 'a'},
      local: {'whatsapp': '2', 'email': 'a'},
      server: {'whatsapp': '1', 'email': 'b'},
    );
    expect(r.clean, isTrue);
    expect(r.merged, {'whatsapp': '2', 'email': 'b'});
  });

  test('mesmo campo com valores diferentes vira conflito e guarda o local', () {
    final r = threeWayMerge(
      base: {'date': '2026-11-03'},
      local: {'date': '2026-11-04'},
      server: {'date': '2026-11-06'},
    );
    expect(r.conflicts, {'date'});
    expect(r.merged['date'], '2026-11-04');
  });

  test('os dois lados chegaram ao mesmo valor: não é conflito', () {
    final r = threeWayMerge(
      base: {'area': 10},
      local: {'area': 12},
      server: {'area': 12},
    );
    expect(r.clean, isTrue);
  });

  test('lista e objeto comparam pelo conteúdo', () {
    final r = threeWayMerge(
      base: {'itens': [1, 2]},
      local: {'itens': [1, 2]},
      server: {'itens': [1, 2, 3]},
    );
    expect(r.clean, isTrue);
    expect(r.merged['itens'], [1, 2, 3]);
  });

  test('campo que o servidor não manda fica com o valor local', () {
    final r = threeWayMerge(
      base: const {},
      local: {'novo': 'x'},
      server: const {},
    );
    expect(r.clean, isTrue);
    expect(r.merged['novo'], 'x');
  });

  test('sem base, valores diferentes são conflito: nada é sobrescrito no escuro', () {
    final r = threeWayMerge(
      base: const {},
      local: {'nome': 'a'},
      server: {'nome': 'b'},
    );
    expect(r.conflicts, {'nome'});
  });
}
