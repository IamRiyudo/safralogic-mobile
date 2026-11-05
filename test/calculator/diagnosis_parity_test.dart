import 'package:flutter_test/flutter_test.dart';

import 'support/vectors.dart';

/// Domínio 8: o plano do diagnóstico do laudo (`GenerateSoilDiagnosisService`).
/// Vetores gerados pelo Java (`DiagnosisVectorsTest`, backend), com o serviço
/// real e a borda (banco e gravação) simulada.
void main() {
  group('diagnóstico', () {
    runVectorFile('diagnosis.json');
  });
}
