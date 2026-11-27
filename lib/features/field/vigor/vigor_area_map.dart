import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radii.dart';
import '../../map/map_config.dart';
import 'vigor_models.dart';

/// O quadrado que o satélite leu em volta do ponto do talhão, desenhado sobre o
/// mapa (`AreaLidaNoMapa` do web). Só desenha: os limites vêm do servidor. Mapa sem
/// interação, para a página continuar rolando; a atribuição do OpenStreetMap fica
/// numa linha própria abaixo (alvo de toque de 44 px), na tela da aba.
class VigorAreaMap extends StatelessWidget {
  const VigorAreaMap({
    super.key,
    required this.area,
    required this.point,
    this.tileProvider,
  });

  final VigorReadingArea area;
  final LatLng point;

  /// Troca nos testes; em produção usa o provedor de rede do `flutter_map`.
  final TileProvider? tileProvider;

  @override
  Widget build(BuildContext context) {
    final southWest = LatLng(area.south, area.west);
    final northEast = LatLng(area.north, area.east);
    return FlutterMap(
      key: ValueKey('${area.south},${area.west},${area.north},${area.east}'),
      options: MapOptions(
        initialCameraFit: CameraFit.bounds(
          bounds: LatLngBounds(southWest, northEast),
          padding: const EdgeInsets.all(48),
        ),
        maxZoom: MapConfig.maxZoom,
        backgroundColor: AppColors.apoio,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.none,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: MapConfig.tileUrl,
          userAgentPackageName: MapConfig.userAgentPackageName,
          tileProvider: tileProvider,
          maxNativeZoom: 19,
        ),
        PolygonLayer(
          polygons: [
            Polygon(
              points: [
                southWest,
                LatLng(area.south, area.east),
                northEast,
                LatLng(area.north, area.west),
              ],
              color: AppColors.marca.withValues(alpha: 0.12),
              borderColor: AppColors.marca,
              borderStrokeWidth: 2,
            ),
          ],
        ),
        MarkerLayer(
          markers: [
            Marker(
              point: point,
              width: 44,
              height: 44,
              alignment: Alignment.topCenter,
              child: const Icon(
                LucideIcons.mapPin,
                size: 40,
                color: AppColors.erro,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A moldura do mapa: raio de campo, filete e a altura do web (208 no celular, 288
/// de 640 px para cima).
class VigorMapFrame extends StatelessWidget {
  const VigorMapFrame({super.key, required this.child, required this.label});

  final Widget child;
  final String label;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).width >= 640 ? 288.0 : 208.0;
    return Semantics(
      container: true,
      label: label,
      child: Container(
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.divisoria),
          borderRadius: BorderRadius.circular(AppRadii.field),
        ),
        child: child,
      ),
    );
  }
}
