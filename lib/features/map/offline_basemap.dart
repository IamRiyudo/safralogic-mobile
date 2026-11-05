import 'dart:io';

import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart' as vt;

import 'local_range_client.dart';

class OfflineBasemapException implements Exception {
  const OfflineBasemapException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Mapa-base vetorial desenhado só com o pacote da UF guardado no aparelho
/// (arquivo PMTiles do Protomaps) e o estilo que vai dentro do app.
///
/// Não toca a rede: o estilo é um asset, os tiles saem do arquivo e a cache de
/// estilo em disco fica desligada (o arquivo já é a cópia local). Quem abre
/// deve chamar [dispose] ao sair da tela.
class OfflineBasemap {
  OfflineBasemap._(this.style, this.attribution);

  static const styleAsset = 'assets/map/protomaps_light.json';

  /// Id da fonte de tiles dentro do estilo gerado pelo Protomaps Basemaps.
  static const sourceId = 'protomaps';

  /// Atribuição exigida pelas licenças: OpenStreetMap (ODbL) e Protomaps.
  static const defaultAttribution = '© OpenStreetMap contributors, Protomaps';

  final vt.Style style;
  final String attribution;

  static Future<OfflineBasemap> open(File pack) async {
    try {
      final provider = await vt.PmTilesVectorTileProvider.open(
        Uri.file(pack.path).toString(),
        client: LocalRangeClient(pack),
      );
      final style = await vt.StyleReader(
        uri: 'asset://$styleAsset',
        cache: false,
        resolveProvider: (id) async => id == sourceId ? _LocalPack(provider) : null,
      ).read();
      final text = style.attributions.map((a) => a.text).join(', ');
      return OfflineBasemap._(style, text.isEmpty ? defaultAttribution : text);
    } on vt.PmTilesException {
      throw const OfflineBasemapException('O pacote de mapa baixado está corrompido. Apague-o e baixe de novo.');
    } on Exception {
      throw const OfflineBasemapException('Não foi possível abrir o mapa baixado. Apague-o e baixe de novo.');
    }
  }

  void dispose() => style.dispose();
}

/// O pacote já é a cópia local: espelhar tile em disco só duplicaria bytes
/// (a cache do pacote de tiles é de até 50 MB por padrão).
class _LocalPack extends vt.VectorTileProvider {
  _LocalPack(this._inner);

  final vt.PmTilesVectorTileProvider _inner;

  @override
  int get maximumZoom => _inner.maximumZoom;

  @override
  int get minimumZoom => _inner.minimumZoom;

  @override
  String get cacheKey => _inner.cacheKey;

  @override
  bool get cacheBytesToDisk => false;

  @override
  Future<vt.TileResponse> load(vt.TileKey tile, {vt.CancellationToken? cancellation}) =>
      _inner.load(tile, cancellation: cancellation);

  @override
  void dispose() => _inner.dispose();
}
