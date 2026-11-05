import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart' as vt;
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/map/local_range_client.dart';
import 'package:safralogic_mobile/features/map/offline_basemap.dart';

/// `test/fixtures/map/belo_horizonte_z12.pmtiles`: recorte real de Belo
/// Horizonte (bbox -43.95,-19.93,-43.92,-19.90, zoom 0 a 12) tirado do build
/// diário do Protomaps com `pmtiles extract`. Dados © OpenStreetMap contributors (ODbL).
const _fixture = 'test/fixtures/map/belo_horizonte_z12.pmtiles';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LocalRangeClient', () {
    late File file;
    setUp(() {
      file = File('${Directory.systemTemp.createTempSync('range').path}/a.bin')
        ..writeAsBytesSync(List.generate(100, (i) => i));
    });
    tearDown(() => file.parent.deleteSync(recursive: true));

    test('atende Range com 206 e só os bytes pedidos', () async {
      final r = await LocalRangeClient(file).get(Uri.parse('file:///a.bin'), headers: {'range': 'bytes=10-19'});
      expect(r.statusCode, 206);
      expect(r.bodyBytes, List.generate(10, (i) => 10 + i));
      expect(r.headers['content-range'], 'bytes 10-19/100');
    });

    test('Range que passa do fim é cortado no fim do arquivo', () async {
      final r = await LocalRangeClient(file).get(Uri.parse('file:///a.bin'), headers: {'range': 'bytes=90-500'});
      expect(r.statusCode, 206);
      expect(r.bodyBytes.length, 10);
    });

    test('Range depois do fim dá 416; sem Range devolve tudo com 200', () async {
      final c = LocalRangeClient(file);
      expect((await c.get(Uri.parse('file:///a.bin'), headers: {'range': 'bytes=100-120'})).statusCode, 416);
      final all = await c.get(Uri.parse('file:///a.bin'));
      expect(all.statusCode, 200);
      expect(all.bodyBytes.length, 100);
    });
  });

  group('OfflineBasemap', () {
    test('abre o pacote local, sem rede, e entrega tile e atribuição', () async {
      final basemap = await OfflineBasemap.open(File(_fixture));
      addTearDown(basemap.dispose);

      expect(basemap.attribution, contains('OpenStreetMap'));
      expect(basemap.attribution, contains('Protomaps'));

      // Tile do centro de BH no zoom 12 (x=1548, y=2279 no esquema XYZ).
      final provider = basemap.style.providers['protomaps']!;
      final tile = await provider.load(const vt.TileKey(12, 1548, 2279));
      expect(tile, isA<vt.TileResponseData>());
      expect((tile as vt.TileResponseData).bytes, isA<Uint8List>());
      expect(tile.bytes.length, greaterThan(100));
      expect(provider.cacheBytesToDisk, isFalse, reason: 'o pacote já é a cópia local');
    });

    test('arquivo que não é PMTiles falha com mensagem clara', () async {
      final bad = File('${Directory.systemTemp.createTempSync('bad').path}/x.pmtiles')
        ..writeAsBytesSync(List.filled(200, 7));
      addTearDown(() => bad.parent.deleteSync(recursive: true));
      await expectLater(OfflineBasemap.open(bad), throwsA(isA<OfflineBasemapException>()));
    });
  });
}
