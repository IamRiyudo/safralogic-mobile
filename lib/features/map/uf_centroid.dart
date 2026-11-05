import 'package:latlong2/latlong.dart';

/// Centro aproximado de cada UF, só como câmera inicial quando a fazenda ainda
/// não tem ponto. Nunca é gravado como localização (mesmos valores do web,
/// `centroideUf.ts`).
const _centroids = <String, LatLng>{
  'AC': LatLng(-9.0238, -70.812), 'AL': LatLng(-9.5713, -36.782), 'AP': LatLng(1.4148, -51.7754),
  'AM': LatLng(-3.4168, -65.8561), 'BA': LatLng(-12.5797, -41.7007), 'CE': LatLng(-5.4984, -39.3206),
  'DF': LatLng(-15.7998, -47.8645), 'ES': LatLng(-19.1834, -40.3089), 'GO': LatLng(-15.827, -49.8362),
  'MA': LatLng(-4.9609, -45.2744), 'MT': LatLng(-12.6819, -56.9211), 'MS': LatLng(-20.7722, -54.7852),
  'MG': LatLng(-18.5122, -44.555), 'PA': LatLng(-3.9014, -52.4788), 'PB': LatLng(-7.24, -36.782),
  'PR': LatLng(-24.8932, -51.4386), 'PE': LatLng(-8.8137, -36.9541), 'PI': LatLng(-7.7183, -42.7289),
  'RJ': LatLng(-22.2469, -42.5165), 'RN': LatLng(-5.4026, -36.9541), 'RS': LatLng(-30.0346, -51.2177),
  'RO': LatLng(-10.9472, -62.8182), 'RR': LatLng(1.9981, -61.33), 'SC': LatLng(-27.2423, -50.2189),
  'SP': LatLng(-22.19, -48.79), 'SE': LatLng(-10.5741, -37.3857), 'TO': LatLng(-10.1753, -48.2982),
};

const brazilCenter = LatLng(-14.235, -51.9253);

/// Centro da UF, ou do Brasil quando a sigla não existe.
LatLng centroidOf(String? uf) => _centroids[uf?.trim().toUpperCase()] ?? brazilCenter;

/// Zoom que cabe a visão inicial: estado quando há UF conhecida, país senão.
double zoomFor(String? uf) => _centroids.containsKey(uf?.trim().toUpperCase()) ? 6 : 4;
