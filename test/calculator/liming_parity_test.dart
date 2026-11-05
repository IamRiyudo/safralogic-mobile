import 'package:flutter_test/flutter_test.dart';

import 'support/vectors.dart';

/// Domínio 4: calagem (saturação por bases, índice SMP, Al e Ca+Mg), regiões,
/// listas de culturas e preenchimento por cultura. Vetores gerados pelo Java
/// (`LimingVectorsTest`, backend).
void main() {
  group('calagem', () {
    runVectorFile('liming.json', where: (c) => c['endpoint'] == 'liming');
    runVectorFile('liming.json', where: (c) => c['endpoint'] == 'liming-smp');
    runVectorFile('liming.json', where: (c) => c['endpoint'] == 'liming-aluminum-calcium-magnesium');
    runVectorFile('liming.json', where: (c) => (c['endpoint'] as String).startsWith('get:'));
  });
}
