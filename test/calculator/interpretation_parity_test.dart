import 'package:flutter_test/flutter_test.dart';

import 'support/vectors.dart';

/// Domínio 6: interpretação do laudo pelos quatro manuais regionais. Vetores
/// gerados pelo Java (`InterpretationVectorsTest`, backend).
void main() {
  group('interpretação', () {
    runVectorFile('interpretation.json');
  });
}
