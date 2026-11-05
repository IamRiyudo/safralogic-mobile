/// "-13,452134" -> -13.452134; aceita vírgula ou ponto. Nulo se não for número.
double? parseCoordinate(String raw) => double.tryParse(raw.trim().replaceAll(',', '.'));

/// -13.452134 -> "-13,452134" (seis casas, vírgula decimal).
String formatCoordinate(double v) => v.toStringAsFixed(6).replaceAll('.', ',');
