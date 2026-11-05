import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// Cliente HTTP que atende `Range` lendo um arquivo local.
///
/// O leitor de PMTiles do `flutter_map_vector_tiles` só sabe pedir bytes por
/// HTTP com `Range`. Em vez de subir um servidor no aparelho, este cliente
/// responde a esses pedidos direto do pacote baixado: nada sai do aparelho e
/// funciona sem sinal.
class LocalRangeClient extends http.BaseClient {
  LocalRangeClient(this.file);

  final File file;

  static final _range = RegExp(r'^bytes=(\d+)-(\d*)$');

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final length = await file.length();
    final header = request.headers['range'];
    final match = header == null ? null : _range.firstMatch(header.trim());

    if (match == null) {
      final bytes = await file.readAsBytes();
      return _response(request, 200, bytes, {});
    }
    final start = int.parse(match.group(1)!);
    if (start >= length) return _response(request, 416, Uint8List(0), {'content-range': 'bytes */$length'});
    final requestedEnd = match.group(2)!.isEmpty ? length - 1 : int.parse(match.group(2)!);
    final end = requestedEnd >= length ? length - 1 : requestedEnd;

    final raf = await file.open();
    try {
      await raf.setPosition(start);
      final bytes = await raf.read(end - start + 1);
      return _response(request, 206, bytes, {'content-range': 'bytes $start-$end/$length'});
    } finally {
      await raf.close();
    }
  }

  http.StreamedResponse _response(http.BaseRequest request, int status, Uint8List bytes, Map<String, String> headers) =>
      http.StreamedResponse(
        Stream.value(bytes),
        status,
        contentLength: bytes.length,
        request: request,
        headers: headers,
      );
}
