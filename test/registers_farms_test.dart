import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/theme/app_theme.dart';
import 'package:safralogic_mobile/features/farms/farm_form_page.dart';
import 'package:safralogic_mobile/core/brazilian_states.dart';
import 'package:safralogic_mobile/features/farms/farm_models.dart';
import 'package:safralogic_mobile/features/farms/farm_page.dart';
import 'package:safralogic_mobile/features/farms/farms_repository.dart';
import 'package:safralogic_mobile/features/farms/farms_tab.dart';
import 'package:safralogic_mobile/features/map/farm_location_page.dart';
import 'package:safralogic_mobile/features/map/map_config.dart';
import 'package:safralogic_mobile/features/map/uf_centroid.dart';
import 'package:safralogic_mobile/features/producers/producers_repository.dart';
import 'package:safralogic_mobile/features/registers/registers_page.dart';

import 'support/register_backend.dart';

/// Tiles que nunca chegam, como em modo avião.
class _BrokenTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(Uint8List(0));
}

Widget _host(Widget child) => MaterialApp(theme: AppTheme.light(), home: child);

void main() {
  group('lista de fazendas', () {
    testWidgets('mostra nome, local, talhões e situação do mapa', (tester) async {
      final backend = RegisterBackend((r) => (
            200,
            page([
              farmJson(1, 'Boa Vista', fields: 3, lat: -17.8, lon: -50.9),
              farmJson(2, 'Santa Maria'),
            ]),
          ));
      await tester.pumpWidget(_host(Scaffold(
        body: FarmsTab(repository: FarmsRepository(dio: backend.dio)),
      )));
      await tester.pumpAndSettle();

      expect(find.text('Boa Vista'), findsOneWidget);
      expect(find.text('Rio Verde, GO'), findsNWidgets(2));
      expect(find.text('3 talhões'), findsOneWidget);
      expect(find.text('Localizada no mapa'), findsOneWidget);
      expect(find.text('Sem localização'), findsOneWidget);
      expect(find.text('Mostrando 1–2 de 2'), findsOneWidget);
    });

    testWidgets('403 do servidor aparece como erro, não como "nenhuma fazenda"', (tester) async {
      final backend = RegisterBackend((r) => (403, {'message': 'Sem acesso a fazendas'}));
      await tester.pumpWidget(_host(Scaffold(
        body: FarmsTab(repository: FarmsRepository(dio: backend.dio)),
      )));
      await tester.pumpAndSettle();

      expect(find.text('Sem acesso a fazendas'), findsOneWidget);
      expect(find.text('Nenhuma fazenda cadastrada'), findsNothing);
    });
  });

  group('formulário de fazenda', () {
    testWidgets('exige o produtor e a UF de 2 letras, e conta o que falta', (tester) async {
      final backend = RegisterBackend((r) => (201, farmJson(9, 'X')));
      await tester.pumpWidget(_host(FarmFormPage(farms: FarmsRepository(dio: backend.dio))));

      expect(find.text('Faltam 4 itens para salvar a fazenda: o produtor, o nome, a cidade e a UF.'), findsOneWidget);
      await tester.tap(find.text('Salvar fazenda'));
      await tester.pump();

      expect(find.text('Escolha o produtor dono da fazenda.'), findsOneWidget);
      expect(find.text('Digite o nome da fazenda (pelo menos 2 letras).'), findsOneWidget);
      expect(find.text('Digite a cidade onde fica a fazenda.'), findsOneWidget);
      expect(find.text('Escolha o estado da fazenda.'), findsOneWidget);
      expect(backend.requests, isEmpty);
    });

    testWidgets('escolhe o produtor na lista e salva com UF em maiúsculas', (tester) async {
      final backend = RegisterBackend((r) {
        if (r.method == 'POST') return (201, farmJson(9, 'Boa Vista'));
        return (200, page([producerJson(4, 'Ana Souza')]));
      });
      FarmDetails? saved;
      await tester.pumpWidget(_host(Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              saved = await Navigator.of(context).push<FarmDetails>(MaterialPageRoute(
                builder: (_) => FarmFormPage(
                  farms: FarmsRepository(dio: backend.dio),
                  producers: ProducersRepository(dio: backend.dio),
                ),
              ));
            },
            child: const Text('abrir'),
          ),
        ),
      )));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Escolher produtor'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana Souza'));
      await tester.pumpAndSettle();

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Boa Vista');
      await tester.enterText(fields.at(1), 'Rio Verde');
      await tester.ensureVisible(find.text('Escolher o estado'));
      await tester.tap(find.text('Escolher o estado'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Goiás'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text('Goiás'));
      await tester.pumpAndSettle();
      expect(find.text('Tudo pronto para salvar a fazenda.'), findsOneWidget);

      await tester.tap(find.text('Salvar fazenda'));
      await tester.pumpAndSettle();

      final post = backend.where('POST', '/farms').single;
      expect(post.body, {'name': 'Boa Vista', 'city': 'Rio Verde', 'state': 'GO', 'producerId': 4});
      expect(saved?.id, 9);
    });

    testWidgets('o seletor de estado traz as 27 siglas, sem digitar', (tester) async {
      final backend = RegisterBackend((r) => (201, farmJson(9, 'X')));
      await tester.pumpWidget(_host(FarmFormPage(farms: FarmsRepository(dio: backend.dio))));
      expect(find.byType(TextField), findsNWidgets(2)); // nome e cidade: a UF não é texto livre
      expect(brazilianStates, hasLength(27));
      expect({for (final s in brazilianStates) s.code}, hasLength(27));
      expect(brazilianStates.map((s) => s.code), containsAll(['AC', 'DF', 'GO', 'SP', 'TO']));
    });

    testWidgets('edição mostra a UF da fazenda e não manda o produtor', (tester) async {
      final backend = RegisterBackend((r) => (200, farmJson(1, 'Boa Vista Nova')));
      final farm = FarmDetails.fromJson(farmJson(1, 'Boa Vista'));
      await tester.pumpWidget(_host(FarmFormPage(farm: farm, farms: FarmsRepository(dio: backend.dio))));

      expect(find.text('Produtor'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'Boa Vista Nova');
      await tester.tap(find.text('Salvar fazenda'));
      await tester.pumpAndSettle();

      final put = backend.where('PUT', '/farms/1').single;
      expect((put.body as Map).containsKey('producerId'), isFalse);
    });
  });

  group('ficha da fazenda e mapa', () {
    RegisterBackend backend0({double? lat, double? lon}) => RegisterBackend((r) {
          if (r.path == '/farms/1') return (200, farmJson(1, 'Boa Vista', lat: lat, lon: lon, fields: 1));
          if (r.path == '/producers/1') return (200, producerJson(1, 'Ana Souza'));
          if (r.path == '/fields') {
            return (200, page([
              {'id': 7, 'farmId': 1, 'identification': 'Talhão 7', 'area': 120.5, 'currentCrop': 'Soja', 'soilType': 'Argiloso'},
            ]));
          }
          return (404, {'message': 'x'});
        });

    Widget farmPage(RegisterBackend b, {TileProvider? tiles}) => _host(FarmPage(
          farmId: 1,
          tileProvider: tiles,
          farms: FarmsRepository(dio: b.dio),
          producers: ProducersRepository(dio: b.dio),
        ));

    testWidgets('com localização mostra o mapa, a atribuição e as coordenadas', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final b = backend0(lat: -17.8, lon: -50.9);
      await tester.pumpWidget(farmPage(b));
      await tester.pumpAndSettle();

      expect(find.text('Localização definida'), findsOneWidget);
      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.text(MapConfig.attribution), findsOneWidget);
      expect(find.text('-17,800000'), findsOneWidget);
      expect(find.text('Ana Souza'), findsOneWidget);
      expect(find.text('Talhão 7'), findsOneWidget);
      expect(find.text('120,5 ha'), findsOneWidget);
      expect(b.where('GET', '/fields').single.query['farmId'], 1);
    });

    testWidgets('sem sinal para os tiles, o mapa avisa e a ficha continua inteira', (tester) async {
      final b = backend0(lat: -17.8, lon: -50.9);
      await tester.pumpWidget(farmPage(b, tiles: _BrokenTiles()));
      await tester.pumpAndSettle();

      // Tiles que não chegam: é o caso "sem sinal".
      expect(find.textContaining('O mapa não carregou'), findsOneWidget);
      expect(find.text('Boa Vista'), findsWidgets);
      expect(find.text('Editar localização'), findsOneWidget);
    });

    testWidgets('sem localização não desenha mapa e oferece marcar', (tester) async {
      final b = backend0();
      await tester.pumpWidget(farmPage(b));
      await tester.pumpAndSettle();

      expect(find.byType(FlutterMap), findsNothing);
      expect(find.text('Sem localização'), findsOneWidget);
      expect(find.text('Marcar localização'), findsOneWidget);
    });

    testWidgets('a URL dos tiles tem padrão OSM e atribuição própria', (tester) async {
      expect(MapConfig.tileUrl, contains('{z}/{x}/{y}'));
      expect(MapConfig.attribution, contains('OpenStreetMap'));
    });

    testWidgets('404 da fazenda diz que não foi encontrada', (tester) async {
      final b = RegisterBackend((r) => (404, {'message': 'x'}));
      await tester.pumpWidget(farmPage(b));
      await tester.pumpAndSettle();
      expect(find.text('fazenda não encontrado'), findsOneWidget);
    });
  });

  group('marcar localização', () {
    final farm = FarmDetails.fromJson(farmJson(1, 'Boa Vista'));

    testWidgets('recusa coordenada fora da faixa e não envia', (tester) async {
      final b = RegisterBackend((r) => (200, farmJson(1, 'Boa Vista', lat: 1, lon: 1)));
      await tester.pumpWidget(_host(FarmLocationPage(farm: farm, repository: FarmsRepository(dio: b.dio))));

      expect(find.text('Faltam 2 itens para salvar a localização: a latitude e a longitude.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), '95');
      await tester.enterText(find.byType(TextField).at(1), '-50,9');
      await tester.tap(find.text('Salvar localização'));
      await tester.pump();

      expect(find.text('A latitude deve estar entre -90 e 90 graus.'), findsOneWidget);
      expect(b.requests, isEmpty);
    });

    testWidgets('aceita vírgula e envia PATCH com números', (tester) async {
      final b = RegisterBackend((r) => (200, farmJson(1, 'Boa Vista', lat: -17.8, lon: -50.9)));
      await tester.pumpWidget(_host(FarmLocationPage(farm: farm, repository: FarmsRepository(dio: b.dio))));

      await tester.enterText(find.byType(TextField).at(0), '-17,8');
      await tester.enterText(find.byType(TextField).at(1), '-50,9');
      await tester.pump();
      await tester.tap(find.text('Salvar localização'));
      await tester.pumpAndSettle();

      final patch = b.where('PATCH', '/farms/1/location').single;
      expect(patch.body, {'latitude': -17.8, 'longitude': -50.9});
    });

    test('conversão de coordenada e centro por UF', () {
      expect(parseCoordinate(' -13,452134 '), -13.452134);
      expect(parseCoordinate('abc'), isNull);
      expect(formatCoordinate(-13.5), '-13,500000');
      expect(centroidOf('go').latitude, closeTo(-15.827, 0.001));
      expect(centroidOf('ZZ'), brazilCenter);
    });
  });

  group('aba Cadastros', () {
    testWidgets('alterna entre Produtores e Fazendas', (tester) async {
      final backend = RegisterBackend((r) {
        if (r.path == '/producers') return (200, page([producerJson(1, 'Ana Souza')]));
        return (200, page([farmJson(2, 'Boa Vista')]));
      });
      await tester.pumpWidget(_host(RegistersPage(
        producers: ProducersRepository(dio: backend.dio),
        farms: FarmsRepository(dio: backend.dio),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Ana Souza'), findsOneWidget);

      await tester.tap(find.text('Fazendas'));
      await tester.pumpAndSettle();
      expect(find.text('Boa Vista'), findsOneWidget);
    });
  });
}
