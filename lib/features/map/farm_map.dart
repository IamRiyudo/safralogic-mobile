import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart' as vt;
import 'package:latlong2/latlong.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radii.dart';
import '../../core/widgets/app_alert.dart';
import 'coordinate_format.dart';
import 'map_config.dart';
import 'offline_basemap.dart';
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
    this.center,
    this.stateCode,
    this.onPick,
    this.height = 220,
    this.tileProvider,
    this.packFile,
  });

  final LatLng? point;

  /// Onde a câmera começa enquanto não há [point] (a sede da fazenda, ao marcar o
  /// ponto de um talhão). Sem ele, vale o centro da UF.
  final LatLng? center;

  /// UF da fazenda, para centralizar a câmera enquanto não há ponto.
  final String? stateCode;
  final ValueChanged<LatLng>? onPick;
  final double height;

  /// Troca nos testes; em produção usa o provedor de rede do `flutter_map`.
  final TileProvider? tileProvider;

  /// Pacote de mapa da UF já baixado (PMTiles). Com ele o mapa é desenhado do
  /// disco, com ou sem sinal; sem ele, ou se não abrir, usa os tiles de rede.
  final File? packFile;

  @override
  State<FarmMap> createState() => _FarmMapState();
}

class _FarmMapState extends State<FarmMap> {
  final _controller = MapController();
  bool _tilesFailed = false;
  bool _ready = false;
  OfflineBasemap? _basemap;

  bool get _picking => widget.onPick != null;

  @override
  void initState() {
    super.initState();
    _openPack();
  }

  Future<void> _openPack() async {
    final pack = widget.packFile;
    if (pack == null) return;
    try {
      final basemap = await OfflineBasemap.open(pack);
      if (!mounted || widget.packFile?.path != pack.path) {
        basemap.dispose();
        return;
      }
      setState(() => _basemap = basemap);
    } on OfflineBasemapException {
      // Pacote ruim: segue com os tiles de rede; a tela de download oferece apagar.
    }
  }

  @override
  void didUpdateWidget(FarmMap old) {
    super.didUpdateWidget(old);
    if (old.packFile?.path != widget.packFile?.path) {
      _basemap?.dispose();
      _basemap = null;
      _openPack();
    }
    final p = widget.point;
    if (_ready && p != null && p != old.point) {
      _controller.move(p, _controller.camera.zoom);
    }
  }

  @override
  void dispose() {
    _basemap?.dispose();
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
    final center = point ?? widget.center ?? centroidOf(widget.stateCode);
    final zoom = point == null && widget.center == null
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
                  if (_basemap case final basemap?)
                    vt.VectorTileLayer(
                      theme: basemap.style.theme,
                      tileProviders: basemap.style.providers,
                      rasterSources: basemap.style.rasterSources,
                      sprites: basemap.style.sprites,
                      glyphs: basemap.style.glyphs,
                    )
                  else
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
                  if (_tilesFailed)
                    Align(
                      alignment: Alignment.bottomLeft,
                      child: _FallbackCoordinates(point: point, picking: _picking),
                    ),
                  SimpleAttributionWidget(source: Text(_basemap?.attribution ?? MapConfig.attribution)),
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
            message:
                'O mapa desta região não foi baixado e não há sinal. O ponto e as coordenadas continuam valendo.',
          ),
        ],
      ],
    );
  }
}

/// Sem fundo de mapa, a coordenada escrita dentro do quadro é o que localiza
/// a fazenda. Fica no canto oposto ao da atribuição.
class _FallbackCoordinates extends StatelessWidget {
  const _FallbackCoordinates({required this.point, required this.picking});

  final LatLng? point;
  final bool picking;

  @override
  Widget build(BuildContext context) {
    final p = point;
    final text = p == null
        ? (picking ? 'Sem ponto marcado. Toque para marcar.' : 'Sem ponto marcado')
        : 'Latitude ${formatCoordinate(p.latitude)}, longitude ${formatCoordinate(p.longitude)}';
    return Container(
      key: const ValueKey('map-fallback-coordinates'),
      margin: const EdgeInsets.all(8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.apoio60,
        border: Border.all(color: AppColors.divisoria),
        borderRadius: BorderRadius.circular(AppRadii.field),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.texto),
      ),
    );
  }
}
