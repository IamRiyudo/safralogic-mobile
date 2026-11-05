import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

/// Falha do download com texto pronto para a tela.
class MapPackException implements Exception {
  const MapPackException(this.message);
  final String message;
  @override
  String toString() => message;
}

typedef PackProgress = void Function(int received, int? total);

/// Baixa o pacote de mapa de uma UF (um arquivo PMTiles) para a pasta da conta
/// e o guarda para uso sem internet.
///
/// - A URL vem de [urlTemplate] (`{uf}` vira a sigla): configurável na
///   compilação, sem endereço fixo no código.
/// - O download é retomável: vai para `<UF>.pmtiles.part` e continua com
///   `Range` de onde parou. Servidor que ignora `Range` recomeça do zero.
/// - O arquivo só ganha o nome final depois de conferido o cabeçalho PMTiles v3.
class MapPackDownloader {
  MapPackDownloader({required this.folder, required this.urlTemplate, Dio? dio}) : _dio = dio ?? Dio();

  final Directory folder;
  final String urlTemplate;
  final Dio _dio;

  /// Sem URL, não há de onde baixar: a tela esconde a oferta.
  bool get configured => urlTemplate.isNotEmpty;

  static final _ufPattern = RegExp(r'^[A-Za-z]{2}$');

  String _uf(String uf) {
    if (!_ufPattern.hasMatch(uf)) throw ArgumentError.value(uf, 'uf', 'Sigla de UF inválida.');
    return uf.toUpperCase();
  }

  File fileOf(String uf) => File('${folder.path}/${_uf(uf)}.pmtiles');
  File _partOf(String uf) => File('${folder.path}/${_uf(uf)}.pmtiles.part');

  Future<bool> isDownloaded(String uf) => fileOf(uf).exists();

  Future<void> delete(String uf) async {
    for (final f in [fileOf(uf), _partOf(uf)]) {
      if (await f.exists()) await f.delete();
    }
  }

  Future<void> download(String uf, {PackProgress? onProgress, CancelToken? cancelToken}) async {
    if (!configured) {
      throw const MapPackException('O download de mapas não está configurado neste app.');
    }
    final code = _uf(uf);
    await folder.create(recursive: true);
    final part = _partOf(code);
    var have = await part.exists() ? await part.length() : 0;

    final Response<ResponseBody> response;
    try {
      response = await _dio.get<ResponseBody>(
        urlTemplate.replaceAll('{uf}', code),
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          headers: {if (have > 0) 'range': 'bytes=$have-'},
          validateStatus: (s) => s == 200 || s == 206 || s == 416 || s == 404,
        ),
      );
    } on DioException catch (e) {
      throw MapPackException(_networkMessage(e));
    }

    final status = response.statusCode;
    if (status == 404) {
      throw const MapPackException('O mapa desta UF ainda não está disponível para baixar.');
    }
    if (status == 416) {
      // O pedaço guardado não bate com o arquivo do servidor: recomeça.
      await part.delete();
      return download(uf, onProgress: onProgress, cancelToken: cancelToken);
    }
    final resumed = status == 206;
    if (!resumed) have = 0;
    final total = _totalOf(response, have);

    final sink = part.openSync(mode: resumed ? FileMode.append : FileMode.write);
    var received = have;
    try {
      await for (final chunk in response.data!.stream) {
        sink.writeFromSync(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
    } on DioException catch (e) {
      throw MapPackException(_networkMessage(e));
    } on Exception {
      throw const MapPackException('A conexão caiu durante o download. Tente de novo: ele continua de onde parou.');
    } finally {
      sink.closeSync();
    }

    if (total != null && received < total) {
      throw const MapPackException('O download parou antes do fim. Tente de novo: ele continua de onde parou.');
    }
    if (!await _hasPmtilesHeader(part)) {
      await part.delete();
      throw const MapPackException('O arquivo baixado não é um pacote de mapa válido. Tente de novo mais tarde.');
    }
    await part.rename(fileOf(code).path);
  }

  int? _totalOf(Response<ResponseBody> r, int have) {
    final length = int.tryParse(r.headers.value(Headers.contentLengthHeader) ?? '');
    if (length == null || length < 0) return null;
    return r.statusCode == 206 ? have + length : length;
  }

  Future<bool> _hasPmtilesHeader(File f) async {
    if (await f.length() < 8) return false;
    final raf = await f.open();
    try {
      final head = await raf.read(8);
      return String.fromCharCodes(head.sublist(0, 7)) == 'PMTiles' && head[7] == 3;
    } finally {
      await raf.close();
    }
  }

  String _networkMessage(DioException e) => switch (e.type) {
        DioExceptionType.cancel => 'Download cancelado.',
        DioExceptionType.connectionError ||
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout =>
          'Sem conexão para baixar o mapa. Conecte-se à internet e tente de novo: ele continua de onde parou.',
        _ => 'Não foi possível baixar o mapa. Tente de novo mais tarde.',
      };
}
