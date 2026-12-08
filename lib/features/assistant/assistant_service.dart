import 'package:dio/dio.dart';

import '../../core/api/api_client.dart';
import 'assistant_models.dart';
import 'sse_parser.dart';

/// Por que a pergunta não foi respondida.
enum AssistantFailure { offline, timeout, tooLarge, rateLimited, server }

class AssistantException implements Exception {
  const AssistantException(this.failure, this.message);

  final AssistantFailure failure;
  final String message;

  @override
  String toString() => message;
}

/// Como terminou o clique em Confirmar, Descartar ou Desfazer.
enum ActionStatus { saved, cancelled, undone, failed, expired }

class ActionOutcome {
  const ActionOutcome(this.status, this.message, {this.undoId, this.link});

  final ActionStatus status;

  /// Frase em português para a pessoa.
  final String message;

  /// Id da ação que desfaz o que foi gravado; ausente quando não há volta.
  final String? undoId;

  /// Caminho da tela do registro no portal (`/talhoes/7`), ou nulo.
  final String? link;
}

const actionExpiredMessage =
    'Este pedido venceu ou já foi usado. Peça de novo ao assistente.';
const invalidDocumentMessage = 'Informe um CPF ou CNPJ válido.';
const actionNoSignalMessage =
    'Não foi possível falar com o sistema. Verifique sua conexão e tente de novo.';

/// Tempo sem receber nenhum byte antes de desistir (o relógio de 60 s do web).
/// No Dio, `receiveTimeout` vale para cada pedaço recebido, não para o total.
const assistantIdleTimeout = Duration(seconds: 60);

/// Fala com `POST /ai/stream` (SSE) e devolve os eventos já interpretados.
/// A chamada gasta IA paga: só o controller a dispara, por ação da pessoa.
class AssistantService {
  AssistantService(this._dio);

  final Dio _dio;

  Stream<AssistantEvent> ask(
    String message, {
    Attachment? attachment,
    CancelToken? cancelToken,
  }) async* {
    try {
      final response = await _dio.post<ResponseBody>(
        '/ai/stream',
        data: {
          'message': message,
          'fileBase64': attachment?.base64,
          'mimeType': attachment?.mimeType,
        },
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          headers: {Headers.acceptHeader: 'text/event-stream'},
          receiveTimeout: assistantIdleTimeout,
        ),
      );
      final body = response.data;
      if (body == null) {
        throw const AssistantException(
          AssistantFailure.server,
          'O assistente não respondeu. Tente de novo.',
        );
      }
      // `await for` e não `yield*`: o `yield*` repassa o erro do stream sem
      // passar pelo catch abaixo, e a falha no meio da resposta ficaria crua.
      await for (final event in parseAssistantStream(body.stream)) {
        yield event;
      }
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) rethrow;
      throw _translate(e);
    }
  }

  /// `POST /ai/actions/{id}/{confirm|cancel|undo}`. Só o id vai no caminho: o que
  /// será gravado já está no servidor. O 404 junta vencida, já usada e de outra
  /// pessoa, de propósito; a tela diz o mesmo nos três casos.
  ///
  /// [document] é o CPF/CNPJ digitado no cartão que pede; vai só no Confirmar.
  Future<ActionOutcome> decide(
    String id,
    ActionDecision decision, {
    String? document,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/ai/actions/${Uri.encodeComponent(id)}/${decision.path}',
        data: decision == ActionDecision.confirm && document != null
            ? {'document': document}
            : null,
      );
      final body = response.data ?? const <String, dynamic>{};
      final status = switch (body['status']) {
        'SAVED' => ActionStatus.saved,
        'CANCELLED' => ActionStatus.cancelled,
        'UNDONE' => ActionStatus.undone,
        _ => ActionStatus.failed,
      };
      final message = body['message'];
      final undo = body['undoActionId'];
      final link = body['link'];
      return ActionOutcome(
        status,
        message is String && message.isNotEmpty
            ? message
            : 'Não foi possível concluir.',
        undoId: undo is String && undo.isNotEmpty ? undo : null,
        link: link is String && link.isNotEmpty ? link : null,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        return const ActionOutcome(ActionStatus.expired, actionExpiredMessage);
      }
      // Documento faltando ou inválido: nada foi gravado e a proposta segue
      // valendo; o cartão mostra o motivo e deixa corrigir.
      final body = e.response?.data;
      if (e.response?.statusCode == 400 &&
          body is Map &&
          body['code'] == 'INVALID_DOCUMENT') {
        final error = body['error'];
        throw AssistantException(
          AssistantFailure.server,
          error is String && error.isNotEmpty ? error : invalidDocumentMessage,
        );
      }
      throw const AssistantException(
        AssistantFailure.server,
        actionNoSignalMessage,
      );
    }
  }

  AssistantException _translate(DioException e) {
    if (e.type == DioExceptionType.receiveTimeout) {
      return const AssistantException(
        AssistantFailure.timeout,
        'A resposta demorou demais e foi interrompida.',
      );
    }
    if (isNetworkError(e)) {
      return const AssistantException(
        AssistantFailure.offline,
        'O assistente precisa de conexão. Verifique o sinal e tente de novo.',
      );
    }
    return switch (e.response?.statusCode) {
      413 => const AssistantException(
        AssistantFailure.tooLarge,
        'O arquivo é grande demais para enviar. O limite é 10 MB.',
      ),
      429 => const AssistantException(
        AssistantFailure.rateLimited,
        'Muitas mensagens em pouco tempo. Aguarde um instante e tente de novo.',
      ),
      _ => const AssistantException(
        AssistantFailure.server,
        'O assistente não conseguiu responder agora. Tente de novo em instantes.',
      ),
    };
  }
}
