import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../../core/widgets/app_alert.dart';
import 'map_config.dart';
import 'uf_centroid.dart';

/// Mapa de uma fazenda. Sem [onPick] é só uma prévia (não captura o gesto, para
/// a página continuar rolando); com [onPick], um toque marca o ponto.
///
/// Sem sinal os tiles não chegam: o mapa mostra um aviso escrito embaixo e a
/// ficha continua inteira (coordenadas, botões). A atribuição dos tiles fica
/// sempre visível no canto inferior direito.
class FarmMap extends StatefulWidget {
  const FarmMap({
    super.key,
    this.point,
    this.stateCode,
    this.onPick,
    this.height = 220,
    this.tileProvider,
  });

  final LatLng? point;

  /// UF da fazenda, para centralizar a câmera enquanto não há ponto.
  final String? stateCode;
  final ValueChanged<LatLng>? onPick;
  final double height;

  /// Troca nos testes; em produção usa o provedor de rede do `flutter_map`.
  final TileProvider? tileProvider;

  @override
  State<FarmMap> createState() => _FarmMapState();
}

class _FarmMapState extends State<FarmMap> {
  final _controller = MapController();
  bool _tilesFailed = false;
  bool _ready = false;

  bool get _picking => widget.onPick != null;

  @override
  void didUpdateWidget(FarmMap old) {
    super.didUpdateWidget(old);
    final p = widget.point;
    if (_ready && p != null && p != old.point) {
      _controller.move(p, _controller.camera.zoom);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _tileError() {
    if (_tilesFailed || !mounted) return;
    // Pode ser chamado durante o layout; adia para o próximo quadro.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_tilesFailed) setState(() => _tilesFailed = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final point = widget.point;
    final center = point ?? centroidOf(widget.stateCode);
    final zoom = point == null
        ? zoomFor(widget.stateCode)
        : (_picking ? MapConfig.pickerZoom : MapConfig.previewZoom);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: point == null
              ? 'Mapa sem ponto marcado'
              : 'Mapa com a fazenda em ${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.field),
            child: SizedBox(
              height: widget.height,
              child: FlutterMap(
                mapController: _controller,
                options: MapOptions(
                  initialCenter: center,
                  initialZoom: zoom,
                  maxZoom: MapConfig.maxZoom,
                  backgroundColor: AppColors.apoio,
                  onMapReady: () => _ready = true,
                  interactionOptions: InteractionOptions(
                    flags: _picking
                        ? InteractiveFlag.drag | InteractiveFlag.pinchZoom | InteractiveFlag.doubleTapZoom
                        : InteractiveFlag.none,
                  ),
                  onTap: _picking ? (_, latLng) => widget.onPick!(latLng) : null,
                ),
                children: [
                  TileLayer(
                    urlTemplate: MapConfig.tileUrl,
                    userAgentPackageName: MapConfig.userAgentPackageName,
                    tileProvider: widget.tileProvider,
                    maxNativeZoom: 19,
                    errorTileCallback: (_, _, _) => _tileError(),
                  ),
                  if (point != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: point,
                          width: 44,
                          height: 44,
                          alignment: Alignment.topCenter,
                          child: const Icon(LucideIcons.mapPin, size: 40, color: AppColors.erro),
                        ),
                      ],
                    ),
                  const SimpleAttributionWidget(source: Text(MapConfig.attribution)),
                ],
              ),
            ),
          ),
        ),
        if (_tilesFailed) ...[
          const SizedBox(height: 8),
          const AppAlert(
            kind: AlertKind.warning,
            icon: LucideIcons.cloudOff,
            message: 'O mapa não carregou, provavelmente por falta de sinal. As coordenadas continuam valendo.',
          ),
        ],
      ],
    );
  }
}
