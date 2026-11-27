import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/format.dart';
import 'package:safralogic_mobile/features/common/error_text.dart';

void main() {
  group('formatTime e formatShortDay', () {
    test('hora com dois dígitos', () {
      expect(formatTime(DateTime(2026, 11, 27, 9, 5)), '09:05');
    });

    test('dia da semana abreviado, dia e mês', () {
      expect(formatShortDay(DateTime(2026, 11, 27)), 'sex., 27/11');
      expect(formatShortDay(DateTime(2026, 11, 29)), 'dom., 29/11');
    });
  });

  group('localizeDates', () {
    test('troca data ISO por dd/MM/aaaa no meio do texto', () {
      expect(localizeDates('Sem previsão disponível para 2026-11-02'), 'Sem previsão disponível para 02/11/2026');
      expect(localizeDates('De 2026-01-05 até 2026-01-09, sem chuva.'), 'De 05/01/2026 até 09/01/2026, sem chuva.');
    });

    test('não mexe no que não é data', () {
      expect(localizeDates('Talhão 2026-A, lote 12-34'), 'Talhão 2026-A, lote 12-34');
      expect(localizeDates('Protocolo 12026-11-021'), 'Protocolo 12026-11-021');
      expect(localizeDates('Nada aqui'), 'Nada aqui');
    });

    test('data com hora também fica sem o formato técnico', () {
      expect(localizeDates('Criado em 2026-11-02T08:30:00'), 'Criado em 02/11/2026 08:30');
    });
  });

  test('mensagem do servidor sai com a data no formato do app', () {
    final error = DioException(
      requestOptions: RequestOptions(path: '/x'),
      response: Response(
        requestOptions: RequestOptions(path: '/x'),
        statusCode: 422,
        data: {'messages': ['Já existe operação em 2026-11-02 neste talhão.']},
      ),
      type: DioExceptionType.badResponse,
    );
    expect(errorText(error, 'falhou'), 'Já existe operação em 02/11/2026 neste talhão.');
  });
}
