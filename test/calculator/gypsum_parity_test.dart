import 'package:flutter_test/flutter_test.dart';

import 'support/vectors.dart';

/// Domínio 5: gesso agrícola (Circular Técnica 32 e Boletim 100). Vetores
/// gerados pelo Java (`GypsumVectorsTest`, backend).
void main() {
  group('gesso', () {
    runVectorFile('gypsum.json', where: (c) => c['endpoint'] == 'gypsum');
    runVectorFile('gypsum.json', where: (c) => c['endpoint'] == 'gypsum-boletim-100');
  });
}
