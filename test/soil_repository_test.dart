import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/sync/engine/record_store.dart';
import 'package:safralogic_mobile/features/soil/soil_models.dart';
import 'package:safralogic_mobile/features/soil/soil_repository.dart';

import 'support/fake_backend.dart';
import 'support/laudos_support.dart';
import 'support/onda4_support.dart';

void main() {
  late Laudos laudos;

  tearDown(() => laudos.close());

  group('lista e detalhe', () {
    test('a lista vem do banco, do mais recente ao mais antigo, sem chamar a rede', () async {
      laudos = await Laudos.open();
      await laudos.seed('soil-analyses', {...analysisJsonOf(id: 1), 'createdAt': '2026-09-01T10:00:00'},
          parentEntity: 'fields', parentId: 3);
      await laudos.seed('soil-analyses', {...analysisJsonOf(id: 2), 'createdAt': '2026-10-01T10:00:00'},
          parentEntity: 'fields', parentId: 3);
      final page = await laudos.soil.page(3, 0);
      expect(page.items.map((a) => a.id), [2, 1]);
      expect(page.totalElements, 2);
      expect(page.isLast, isTrue);
      expect(laudos.backend.requests, isEmpty);
    });

    test('talhão sem laudo devolve página vazia', () async {
      laudos = await Laudos.open();
      expect((await laudos.soil.page(3, 0)).items, isEmpty);
    });
  });

  group('enviar PDF', () {
    test('sem sinal: copia para a pasta da conta, entra na fila e aparece como aguardando envio', () async {
      laudos = await Laudos.open();
      final created = await laudos.soil.upload(3, pdfBytes(), 'solo-2026.pdf', clientRequestId: 'chave-1');
      await laudos.settle();

      expect(created.id, isNegative);
      expect(created.waitingUpload, isTrue);
      expect(created.state, isNull);
      expect(File(created.localPdfPath!).existsSync(), isTrue);
      expect(created.localPdfPath, startsWith(laudos.dir.path));
      expect(created.localPdfPath, endsWith('/solo-2026.pdf'));

      final entry = (await laudos.local.outbox()).single;
      final payload = jsonDecode(entry.payloadJson) as Map<String, dynamic>;
      expect(payload['method'], 'POST');
      expect(payload['path'], '/fields/3/soil-analyses');
      expect(payload['body'], {'clientRequestId': 'chave-1'});
      expect(payload['filePath'], created.localPdfPath);
      // O PDF fica para abrir depois de enviado.
      expect(payload.containsKey('deleteFileAfterSend'), isFalse);

      final listed = (await laudos.soil.page(3, 0)).items.single;
      expect(listed.waitingUpload, isTrue);
    });

    test('com sinal: sobe em multipart com a chave, o nome original e o tipo PDF, e guarda o dado oficial', () async {
      laudos = await Laudos.open(
        handler: (r) => FakeReply(201, {...analysisJsonOf(id: 9, status: 'PENDING', name: 'solo-2026.pdf')}),
      );
      final created = await laudos.soil.upload(3, pdfBytes(), 'solo-2026.pdf', clientRequestId: 'chave-2');
      await laudos.settle();

      final post = laudos.backend.where('POST', '/fields/3/soil-analyses').single;
      expect({for (final f in post.form.fields) f.key: f.value}, {'clientRequestId': 'chave-2'});
      final file = post.form.files.single;
      expect(file.key, 'file');
      expect(file.value.filename, 'solo-2026.pdf');
      expect(file.value.contentType.toString(), 'application/pdf');
      expect(await laudos.local.outbox(), isEmpty);

      final listed = (await laudos.soil.page(3, 0)).items.single;
      expect(listed.id, 9);
      expect(listed.waitingUpload, isFalse);
      expect(listed.state, ExtractionState.pending);
      // A tela que ainda segura o id de antes encontra o laudo oficial.
      expect((await laudos.local.data.byId('soil-analyses', created.id))!['id'], 9);
      // O PDF enviado continua no aparelho.
      expect(File(created.localPdfPath!).existsSync(), isTrue);
    });

    test('recusa do servidor fica na fila com o motivo, sem perder o laudo', () async {
      laudos = await Laudos.open(handler: (_) => serverError(422, 'O arquivo não é um PDF válido (assinatura %PDF ausente).'));
      await laudos.soil.upload(3, pdfBytes(), 'solo.pdf');
      await laudos.settle();
      final entry = (await laudos.local.outbox()).single;
      expect(entry.state, 'blocked');
      expect(entry.lastError, contains('assinatura'));
      expect((await laudos.soil.page(3, 0)).items, hasLength(1));
    });

    test('talhão que ainda não subiu: o caminho leva a referência do talhão', () async {
      laudos = await Laudos.open();
      final field = await laudos.local.data.create(
        'fields',
        parentId: 1,
        parentPath: 'farms',
        data: {'farmId': 1, 'identification': 'Novo', 'area': 5},
        request: _post('/fields'),
      );
      await laudos.soil.upload(field['id'] as int, pdfBytes(), 'solo.pdf');
      final entries = await laudos.local.outbox();
      final path = (jsonDecode(entries.last.payloadJson) as Map)['path'] as String;
      expect(path, matches(RegExp(r'^/fields/@local:[0-9a-f-]{36}/soil-analyses$')));
    });

    test('valida tipo, 15 MB e assinatura %PDF antes de guardar', () async {
      laudos = await Laudos.open();
      expect(SoilRepository.validate('foto.jpg', pdfBytes()), contains('não é PDF'));
      expect(SoilRepository.validate('a.pdf', pdfBytes(size: SoilRepository.maxBytes + 1)), contains('15 MB'));
      expect(SoilRepository.validate('a.pdf', pdfBytes(size: SoilRepository.maxBytes)), isNull);
      expect(SoilRepository.validate('a.pdf', Uint8List.fromList(List.filled(50, 7))), contains('PDF válido'));
      expect(SoilRepository.validate('a.pdf', Uint8List.fromList([0xEF, 0xBB, 0xBF, 0x25, 0x50, 0x44, 0x46, 1])), isNull);
      await expectLater(
        laudos.soil.upload(3, Uint8List.fromList(List.filled(50, 7)), 'a.pdf'),
        throwsA(isA<DioException>()),
      );
      expect(await laudos.local.outbox(), isEmpty);
    });
  });

  group('excluir', () {
    test('laudo já no servidor sai da lista e o DELETE sobe pela fila', () async {
      laudos = await Laudos.open(handler: (_) => FakeReply(204));
      await laudos.seedAnalysis();
      final analysis = (await laudos.soil.page(3, 0)).items.single;
      await laudos.soil.delete(analysis);
      expect((await laudos.soil.page(3, 0)).items, isEmpty);
      await laudos.settle();
      expect(laudos.backend.where('DELETE', '/soil-analyses/5'), hasLength(1));
    });

    test('laudo que nunca subiu some sem chamar o servidor e apaga a cópia do PDF', () async {
      laudos = await Laudos.open();
      final created = await laudos.soil.upload(3, pdfBytes(), 'solo.pdf');
      await laudos.soil.delete(created);
      await laudos.settle();
      expect(await laudos.local.outbox(), isEmpty);
      expect((await laudos.soil.page(3, 0)).items, isEmpty);
      expect(File(created.localPdfPath!).existsSync(), isFalse);
      expect(laudos.backend.requests.where((r) => r.method == 'DELETE'), isEmpty);
    });
  });

  group('PDF', () {
    test('baixa uma vez, guarda na pasta da conta e abre sem sinal da segunda', () async {
      var online = true;
      laudos = await Laudos.open();
      laudos.backend
        ..handler = (_) {
          if (!online) throw StateError('offline');
          return FakeReply(200, {});
        }
        ..bytesFor = (r) => online ? pdfBytes(size: 7) : null;
      await laudos.seedAnalysis();
      final analysis = (await laudos.soil.page(3, 0)).items.single;

      expect((await laudos.soil.pdf(analysis)).length, 7);
      online = false;
      expect((await laudos.soil.pdf(analysis)).length, 7);
      expect(laudos.backend.where('GET', '/soil-analyses/pdf/analises-solo/3/5.pdf'), hasLength(1));
    });

    test('sem arquivo guardado e sem sinal: mensagem clara', () async {
      laudos = await Laudos.open();
      await laudos.seedAnalysis();
      final analysis = (await laudos.soil.page(3, 0)).items.single;
      await expectLater(
        laudos.soil.pdf(analysis),
        throwsA(
          isA<DioException>().having(
            (e) => (e.response!.data as Map)['messages'].first,
            'mensagem',
            contains('não foi baixado neste aparelho e não há sinal'),
          ),
        ),
      );
    });

    test('laudo escolhido e ainda não enviado abre do arquivo do aparelho', () async {
      laudos = await Laudos.open();
      final created = await laudos.soil.upload(3, pdfBytes(size: 33), 'solo.pdf');
      expect((await laudos.soil.pdf(created)).length, 33);
      expect(laudos.backend.requests.where((r) => r.method == 'GET'), isEmpty,
          reason: 'abre do aparelho, sem baixar; o envio do laudo pode correr ao lado');
    });

    test('excluir o laudo apaga o PDF baixado', () async {
      laudos = await Laudos.open(handler: (_) => FakeReply(204));
      laudos.backend.bytesFor = (r) => r.path.startsWith('/soil-analyses/pdf/') ? pdfBytes(size: 7) : null;
      await laudos.seedAnalysis();
      final analysis = (await laudos.soil.page(3, 0)).items.single;
      await laudos.soil.pdf(analysis);
      expect(await laudos.files.cached(analysis.objectKey), isNotNull);
      await laudos.soil.delete(analysis);
      expect(await laudos.files.cached(analysis.objectKey), isNull);
    });
  });

  group('diagnóstico', () {
    test('calcula no aparelho com as camadas do banco e deixa a gravação na fila', () async {
      laudos = await Laudos.open();
      await laudos.seedAnalysis();
      await laudos.seedLayer(layerOf());
      await laudos.seedLayer(layerOf(id: 11, rowIndex: 1, from: 20, to: 40));

      final diagnosis = await laudos.soil.diagnose(5);
      expect(diagnosis.generated.map((g) => g.method), contains('SOIL_FERTILITY_INDICES'));
      expect(diagnosis.generated.map((g) => g.method), contains('LIMING_BASE_SATURATION'));
      expect(diagnosis.generated.map((g) => g.layer), contains('camada de 0 a 20 cm'));

      final entry = (await laudos.local.outbox()).single;
      expect(entry.kind, SoilRepository.diagnoseKind);
      expect((jsonDecode(entry.payloadJson) as Map)['path'], '/soil-analyses/5/diagnosis');
    });

    test('laudo sem camadas no aparelho diz o que falta', () async {
      laudos = await Laudos.open();
      await laudos.seedAnalysis();
      await expectLater(laudos.soil.diagnose(5), throwsA(isA<DioException>()));
      expect(await laudos.local.outbox(), isEmpty);
    });

    test('camada que não confere vira pendência e não entra no plano', () async {
      laudos = await Laudos.open();
      await laudos.seedAnalysis();
      await laudos.seedLayer({...layerOf(), 'consistencyStatus': 'DIVERGENT'});
      final diagnosis = await laudos.soil.diagnose(5);
      expect(diagnosis.generated, isEmpty);
      expect(diagnosis.pending.single, contains('não batem com o laudo'));
    });
  });
}

SyncRequest _post(String path) => SyncRequest(method: 'POST', path: path);
