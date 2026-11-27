import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:safralogic_mobile/features/farms/farm_form_page.dart';
import 'package:safralogic_mobile/core/brazilian_states.dart';
import 'package:safralogic_mobile/features/farms/farm_models.dart';
import 'package:safralogic_mobile/features/farms/farm_page.dart';
import 'package:safralogic_mobile/features/farms/farms_tab.dart';
import 'package:safralogic_mobile/features/farms/weather/farm_forecast_repository.dart';
import 'package:safralogic_mobile/features/map/farm_location_page.dart';
import 'package:safralogic_mobile/features/map/map_config.dart';
import 'package:safralogic_mobile/features/map/uf_centroid.dart';
import 'package:safralogic_mobile/features/registers/registers_page.dart';

import 'support/fake_backend.dart';
import 'support/local_support.dart';
import 'support/register_local.dart';

/// Tiles que nunca chegam, como em modo avião.
class _BrokenTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(Uint8List(0));
}

void main() {
  late TestLocal local;
  late Repos repos;

  setUp(() {
    local = TestLocal();
    repos = Repos(local);
  });
  tearDown(() => local.close());

  Future<void> seedAna(WidgetTester tester) => tester.runAsync(() => seedRow(local, 'producers', producerJson(4, 'Ana Souza')));

  group('lista de fazendas', () {
    testWidgets('mostra nome, local, talhões e situação do mapa', (tester) async {
      await tester.runAsync(() async {
        await seedRow(local, 'producers', producerJson(1, 'Ana Souza'));
        await seedRow(local, 'farms', farmJson(1, 'Boa Vista', lat: -17.8, lon: -50.9), parentEntity: 'producers', parentId: 1);
        await seedRow(local, 'farms', farmJson(2, 'Santa Maria'), parentEntity: 'producers', parentId: 1);
        for (var i = 1; i <= 3; i++) {
          await seedRow(local, 'fields', fieldJson(i, name: 'Talhão $i'), parentEntity: 'farms', parentId: 1);
        }
      });
      await tester.pumpWidget(host(Scaffold(body: FarmsTab(repository: repos.farms))));
      await tester.pumpAndSettle();

      expect(find.text('Boa Vista'), findsOneWidget);
      expect(find.text('Rio Verde, GO'), findsNWidgets(2));
      expect(find.text('3 talhões'), findsOneWidget);
      expect(find.text('Localizada no mapa'), findsOneWidget);
      expect(find.text('Sem localização'), findsOneWidget);
      expect(find.text('Mostrando 1–2 de 2'), findsOneWidget);
    });

    testWidgets('sem nenhuma fazenda no aparelho oferece cadastrar', (tester) async {
      await tester.pumpWidget(host(Scaffold(body: FarmsTab(repository: repos.farms))));
      await tester.pumpAndSettle();
      expect(find.text('Nenhuma fazenda cadastrada'), findsOneWidget);
    });
  });

  group('formulário de fazenda', () {
    testWidgets('exige o produtor e a UF de 2 letras, e conta o que falta', (tester) async {
      await tester.pumpWidget(host(FarmFormPage(farms: repos.farms)));

      expect(find.text('Faltam 4 itens para salvar a fazenda: o produtor, o nome, a cidade e a UF.'), findsOneWidget);
      await tester.tap(find.text('Salvar fazenda'));
      await tester.pump();

      expect(find.text('Escolha o produtor dono da fazenda.'), findsOneWidget);
      expect(find.text('Digite o nome da fazenda (pelo menos 2 letras).'), findsOneWidget);
      expect(find.text('Digite a cidade onde fica a fazenda.'), findsOneWidget);
      expect(find.text('Escolha o estado da fazenda.'), findsOneWidget);
      expect(local.writes, 0);
    });

    testWidgets('escolhe o produtor na lista e grava com UF em maiúsculas e a chave', (tester) async {
      await seedAna(tester);
      FarmDetails? saved;
      await tester.pumpWidget(host(Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              saved = await Navigator.of(context).push<FarmDetails>(MaterialPageRoute(
                builder: (_) => FarmFormPage(farms: repos.farms, producers: repos.producers),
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

      final entry = (await tester.runAsync(local.outbox))!.single;
      expect(pathOf(entry), '/farms');
      expect(bodyOf(entry)['clientRequestId'], matches(RegExp(r'^[0-9a-f-]{36}$')));
      expect(bodyOf(entry)..remove('clientRequestId'), {
        'name': 'Boa Vista',
        'city': 'Rio Verde',
        'state': 'GO',
        'producerId': 4,
      });
      expect(saved!.id, isNegative);
      expect(saved!.producerId, 4);
    });

    testWidgets('o seletor de estado traz as 27 siglas, sem digitar', (tester) async {
      await tester.pumpWidget(host(FarmFormPage(farms: repos.farms)));
      expect(find.byType(TextField), findsNWidgets(2)); // nome e cidade: a UF não é texto livre
      expect(brazilianStates, hasLength(27));
      expect({for (final s in brazilianStates) s.code}, hasLength(27));
      expect(brazilianStates.map((s) => s.code), containsAll(['AC', 'DF', 'GO', 'SP', 'TO']));
    });

    testWidgets('edição mostra a UF da fazenda e não manda o produtor', (tester) async {
      await tester.runAsync(() async {
        await seedRow(local, 'producers', producerJson(1, 'Ana Souza'));
        await seedRow(local, 'farms', farmJson(1, 'Boa Vista'), parentEntity: 'producers', parentId: 1);
      });
      final farm = FarmDetails.fromJson(farmJson(1, 'Boa Vista'));
      await tester.pumpWidget(host(FarmFormPage(farm: farm, farms: repos.farms)));

      expect(find.text('Produtor'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'Boa Vista Nova');
      await tester.tap(find.text('Salvar fazenda'));
      await tester.pumpAndSettle();

      final entry = (await tester.runAsync(local.outbox))!.single;
      expect(pathOf(entry), '/farms/1');
      expect(bodyOf(entry).containsKey('producerId'), isFalse);
      expect(bodyOf(entry)['name'], 'Boa Vista Nova');
    });
  });

  group('ficha da fazenda e mapa', () {
    Future<void> seedBoaVista(WidgetTester tester, {double? lat, double? lon}) => tester.runAsync(() async {
      await seedRow(local, 'producers', producerJson(1, 'Ana Souza'));
      await seedRow(local, 'farms', farmJson(1, 'Boa Vista', lat: lat, lon: lon), parentEntity: 'producers', parentId: 1);
      await seedRow(local, 'fields', {...fieldJson(7, name: 'Talhão 7'), 'area': 120.5}, parentEntity: 'farms', parentId: 1);
    });

    Widget farmPage({TileProvider? tiles, int id = 1}) => host(FarmPage(
          farmId: id,
          tileProvider: tiles,
          farms: repos.farms,
          producers: repos.producers,
          forecast: FarmForecastRepository(
            Dio(BaseOptions(baseUrl: 'http://fake.test'))..httpClientAdapter = FakeBackend.offline(),
            local.data,
          ),
        ));

    testWidgets('com localização mostra o mapa, a atribuição e as coordenadas', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await seedBoaVista(tester, lat: -17.8, lon: -50.9);
      await tester.pumpWidget(farmPage());
      await tester.pumpAndSettle();

      expect(find.text('Localização definida'), findsOneWidget);
      expect(find.byType(FlutterMap), findsOneWidget);
      expect(find.text(MapConfig.attribution), findsOneWidget);
      expect(find.text('-17,800000'), findsOneWidget);
      expect(find.text('Ana Souza'), findsOneWidget);
      expect(find.text('Talhão 7'), findsOneWidget);
      expect(find.text('120,5 ha'), findsOneWidget);
    });

    testWidgets('a ficha traz a previsão do tempo e, sem sinal nem cópia, diz Sem conexão', (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await seedBoaVista(tester, lat: -17.8, lon: -50.9);
      await tester.pumpWidget(farmPage());
      await tester.pumpAndSettle();

      expect(find.text('Previsão do tempo'), findsOneWidget);
      expect(find.text('Sem conexão'), findsOneWidget);
      expect(find.textContaining('Dados:', findRichText: true), findsOneWidget);
    });

    testWidgets('sem sinal para os tiles, o mapa avisa e a ficha continua inteira', (tester) async {
      await seedBoaVista(tester, lat: -17.8, lon: -50.9);
      await tester.pumpWidget(farmPage(tiles: _BrokenTiles()));
      await tester.pumpAndSettle();

      // Tiles que não chegam: é o caso "sem sinal" e "mapa não baixado".
      expect(find.textContaining('O mapa desta região não foi baixado'), findsOneWidget);
      // O ponto e as coordenadas ficam dentro do próprio mapa, sem fundo de tile.
      expect(find.byKey(const ValueKey('map-fallback-coordinates')), findsOneWidget);
      expect(find.text('Latitude -17,800000, longitude -50,900000'), findsOneWidget);
      expect(find.byIcon(LucideIcons.mapPin), findsOneWidget);
      expect(find.text('Boa Vista'), findsWidgets);
      expect(find.text('Editar localização'), findsOneWidget);
    });

    testWidgets('sem localização não desenha mapa e oferece marcar', (tester) async {
      await seedBoaVista(tester);
      await tester.pumpWidget(farmPage());
      await tester.pumpAndSettle();

      expect(find.byType(FlutterMap), findsNothing);
      expect(find.text('Sem localização'), findsOneWidget);
      expect(find.text('Marcar localização'), findsOneWidget);
    });

    testWidgets('a URL dos tiles tem padrão OSM e atribuição própria', (tester) async {
      expect(MapConfig.tileUrl, contains('{z}/{x}/{y}'));
      expect(MapConfig.attribution, contains('OpenStreetMap'));
    });

    testWidgets('fazenda que não está no aparelho diz que não foi encontrada', (tester) async {
      await tester.pumpWidget(farmPage(id: 9));
      await tester.pumpAndSettle();
      expect(find.text('fazenda não encontrado'), findsOneWidget);
    });

    testWidgets('excluir fazenda tira os talhões do aparelho e deixa o pedido na fila', (tester) async {
      await seedBoaVista(tester);
      await tester.pumpWidget(farmPage());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Excluir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Excluir fazenda').last);
      await tester.pumpAndSettle();

      final queue = (await tester.runAsync(local.outbox))!;
      expect(queue.map((e) => '${methodOf(e)} ${pathOf(e)}'), ['DELETE /farms/1']);
      expect(await tester.runAsync(() => local.data.all('fields')), isEmpty);
    });
  });

  group('marcar localização', () {
    final farm = FarmDetails.fromJson(farmJson(1, 'Boa Vista'));

    Future<void> seedFarm(WidgetTester tester) => tester.runAsync(() async {
      await seedRow(local, 'producers', producerJson(1, 'Ana Souza'));
      await seedRow(local, 'farms', farmJson(1, 'Boa Vista'), parentEntity: 'producers', parentId: 1);
    });

    testWidgets('recusa coordenada fora da faixa e não grava', (tester) async {
      await seedFarm(tester);
      await tester.pumpWidget(host(FarmLocationPage(farm: farm, repository: repos.farms)));

      expect(find.text('Faltam 2 itens para salvar a localização: a latitude e a longitude.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), '95');
      await tester.enterText(find.byType(TextField).at(1), '-50,9');
      await tester.tap(find.text('Salvar localização'));
      await tester.pump();

      expect(find.text('A latitude deve estar entre -90 e 90 graus.'), findsOneWidget);
      expect(local.writes, 0);
    });

    testWidgets('coordenada digitada, sem mapa, vira PATCH na fila com números', (tester) async {
      await seedFarm(tester);
      await tester.pumpWidget(host(FarmLocationPage(farm: farm, repository: repos.farms)));

      await tester.enterText(find.byType(TextField).at(0), '-17,8');
      await tester.enterText(find.byType(TextField).at(1), '-50,9');
      await tester.pump();
      await tester.tap(find.text('Salvar localização'));
      await tester.pumpAndSettle();

      final entry = (await tester.runAsync(local.outbox))!.single;
      expect(methodOf(entry), 'PATCH');
      expect(pathOf(entry), '/farms/1/location');
      expect(bodyOf(entry), {'latitude': -17.8, 'longitude': -50.9});
      final row = (await tester.runAsync(() => local.data.byId('farms', 1)))!;
      expect(row['latitude'], -17.8);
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
      await tester.runAsync(() async {
        await seedRow(local, 'producers', producerJson(1, 'Ana Souza'));
        await seedRow(local, 'farms', farmJson(2, 'Boa Vista'), parentEntity: 'producers', parentId: 1);
      });
      await tester.pumpWidget(host(RegistersPage(producers: repos.producers, farms: repos.farms)));
      await tester.pumpAndSettle();
      expect(find.text('Ana Souza'), findsOneWidget);

      await tester.tap(find.text('Fazendas'));
      await tester.pumpAndSettle();
      expect(find.text('Boa Vista'), findsOneWidget);
    });
  });
}
