import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_vector_tiles/flutter_map_vector_tiles.dart' as vt;
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:safralogic_mobile/features/map/farm_map.dart';
import 'package:safralogic_mobile/features/map/map_config.dart';

import 'support/register_local.dart';

const _fixture = 'test/fixtures/map/belo_horizonte_z12.pmtiles';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // A camada vetorial pede a pasta de cache ao path_provider (plugin ausente no teste).
  setUp(() {
    final cache = Directory.systemTemp.createTempSync('vtcache');
    addTearDown(() => cache.deleteSync(recursive: true));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => cache.path,
    );
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), null));
  });

  const bh = LatLng(-19.915, -43.935);

  testWidgets('com pacote baixado, desenha o mapa vetorial local e mostra a atribuição do Protomaps', (tester) async {
    await tester.pumpWidget(host(Scaffold(body: FarmMap(point: bh, stateCode: 'MG', packFile: File(_fixture)))));
    // O pacote abre em segundo plano (leitura de arquivo): dá tempo real a ele.
    for (var i = 0; i < 20 && find.byType(vt.VectorTileLayer).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }

    expect(find.byType(vt.VectorTileLayer), findsOneWidget);
    expect(find.byType(TileLayer), findsNothing);
    expect(find.textContaining('Protomaps'), findsOneWidget);
    expect(find.textContaining('OpenStreetMap'), findsOneWidget);
    expect(find.textContaining('não foi baixado'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('pacote corrompido não derruba a tela: cai para os tiles de rede', (tester) async {
    final dir = Directory.systemTemp.createTempSync('badpack');
    addTearDown(() => dir.deleteSync(recursive: true));
    final bad = File('${dir.path}/MG.pmtiles')..writeAsBytesSync(List.filled(300, 9));
    await tester.pumpWidget(host(Scaffold(body: FarmMap(point: bh, stateCode: 'MG', packFile: bad))));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();

    expect(find.byType(TileLayer), findsOneWidget);
    expect(find.byType(vt.VectorTileLayer), findsNothing);
    expect(find.text(MapConfig.attribution), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
