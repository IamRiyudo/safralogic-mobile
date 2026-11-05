import 'package:flutter_test/flutter_test.dart';

import 'support/vectors.dart';

/// Domínio 7: adubação de soja e milho pelos quatro manuais regionais. Vetores
/// gerados pelo Java (`FertilizationVectorsTest`, backend).
void main() {
  group('adubação', () {
    runVectorFile('fertilization.json');
  });
}
