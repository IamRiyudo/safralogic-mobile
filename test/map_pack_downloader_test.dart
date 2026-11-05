import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/map/map_pack_downloader.dart';

/// Servidor local que entende `Range`, como o armazenamento de verdade.
class _PackServer {
  _PackServer(this.bytes);
  final Uint8List bytes;
  late HttpServer server;
  final ranges = <String?>[];
  bool ignoreRange = false;
  int? dropAfter; // derruba a conexão depois de N bytes na primeira resposta

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      if (req.uri.path == '/missing/MG.pmtiles') {
        req.response.statusCode = 404;
        await req.response.close();
        return;
      }
      final range = req.headers.value('range');
      ranges.add(range);
      final start = (!ignoreRange && range != null) ? int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!) : 0;
      if (start >= bytes.length) {
        req.response.statusCode = 416;
        await req.response.close();
        return;
      }
      req.response.statusCode = start > 0 ? 206 : 200;
      final body = bytes.sublist(start);
      req.response.contentLength = body.length;
      if (dropAfter != null) {
        final n = dropAfter!;
        dropAfter = null;
        req.response.add(body.sublist(0, n));
        await req.response.flush();
        // Fechar com menos bytes que o Content-Length derruba a conexão.
        try {
          await req.response.close();
        } on HttpException {
          // esperado
        }
        return;
      }
      req.response.add(body);
      await req.response.close();
    });
  }

  String url(String name) => 'http://127.0.0.1:${server.port}/$name';
  Future<void> stop() => server.close(force: true);
}

Uint8List _archive(int size) {
  final b = Uint8List(size);
  b.setRange(0, 7, 'PMTiles'.codeUnits);
  b[7] = 3;
  for (var i = 8; i < size; i++) {
    b[i] = i % 251;
  }
  return b;
}

void main() {
  late Directory dir;
  late _PackServer server;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pack_test');
    server = _PackServer(_archive(300000));
    await server.start();
  });
  tearDown(() async {
    await server.stop();
    await dir.delete(recursive: true);
  });

  MapPackDownloader make({String? template}) => MapPackDownloader(
        folder: dir,
        urlTemplate: template ?? 'http://127.0.0.1:${server.server.port}/{uf}.pmtiles',
        dio: Dio(),
      );

  test('sem URL configurada, o download fica desligado', () {
    final d = MapPackDownloader(folder: dir, urlTemplate: '');
    expect(d.configured, isFalse);
  });

  test('baixa o pacote da UF para a pasta, com progresso, e acusa como baixado', () async {
    final d = make();
    expect(await d.isDownloaded('mg'), isFalse);
    final seen = <int>[];
    await d.download('mg', onProgress: (received, total) => seen.add(received));
    expect(await d.isDownloaded('MG'), isTrue);
    expect(d.fileOf('MG').path, '${dir.path}/MG.pmtiles');
    expect(await d.fileOf('MG').readAsBytes(), server.bytes);
    expect(seen.last, 300000);
    expect(File('${dir.path}/MG.pmtiles.part').existsSync(), isFalse);
  });

  test('retoma do ponto onde parou, sem baixar tudo de novo', () async {
    server.dropAfter = 100000;
    final d = make();
    await expectLater(d.download('MG'), throwsA(isA<MapPackException>()));
    final part = File('${dir.path}/MG.pmtiles.part');
    expect(part.existsSync(), isTrue);
    final have = part.lengthSync();
    expect(have, greaterThan(0));
    expect(await d.isDownloaded('MG'), isFalse);

    await d.download('MG');
    expect(server.ranges.last, 'bytes=$have-');
    expect(await d.fileOf('MG').readAsBytes(), server.bytes);
  });

  test('servidor que ignora Range recomeça do zero sem corromper', () async {
    server.dropAfter = 50000;
    final d = make();
    await expectLater(d.download('MG'), throwsA(isA<MapPackException>()));
    server.ignoreRange = true;
    await d.download('MG');
    expect(await d.fileOf('MG').readAsBytes(), server.bytes);
  });

  test('arquivo que não é PMTiles é recusado e não fica guardado', () async {
    final bad = _PackServer(Uint8List.fromList(List.filled(1000, 1)));
    await bad.start();
    addTearDown(bad.stop);
    final d = MapPackDownloader(
      folder: dir,
      urlTemplate: 'http://127.0.0.1:${bad.server.port}/{uf}.pmtiles',
      dio: Dio(),
    );
    await expectLater(
      d.download('MG'),
      throwsA(isA<MapPackException>().having((e) => e.message, 'message', contains('não é um pacote de mapa'))),
    );
    expect(await d.isDownloaded('MG'), isFalse);
    expect(File('${dir.path}/MG.pmtiles.part').existsSync(), isFalse);
  });

  test('pacote inexistente no servidor vira mensagem clara', () async {
    final d = make(template: 'http://127.0.0.1:${server.server.port}/missing/{uf}.pmtiles');
    await expectLater(
      d.download('MG'),
      throwsA(isA<MapPackException>().having((e) => e.message, 'message', contains('ainda não está disponível'))),
    );
  });

  test('UF inválida é recusada antes de montar caminho (sem path traversal)', () {
    final d = make();
    expect(() => d.fileOf('../x'), throwsArgumentError);
    expect(() => d.fileOf('M'), throwsArgumentError);
  });

  test('apagar remove o pacote e o resto parcial', () async {
    final d = make();
    await d.download('MG');
    File('${dir.path}/MG.pmtiles.part').writeAsBytesSync([1]);
    await d.delete('MG');
    expect(await d.isDownloaded('MG'), isFalse);
    expect(File('${dir.path}/MG.pmtiles.part').existsSync(), isFalse);
  });
}
