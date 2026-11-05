import 'package:flutter_test/flutter_test.dart';

import 'support/vectors.dart';

/// Domínio 3: índices do complexo sortivo e balanço de cátions. Vetores
/// gerados pelo Java (`IndicesVectorsTest`, backend).
void main() {
  group('índices e balanço de cátions', () {
    runVectorFile('indices.json', where: (c) => c['endpoint'] == 'soil-fertility-indices');
    runVectorFile('indices.json', where: (c) => c['endpoint'] == 'cation-balance');
  });
}
