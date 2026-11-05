import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/features/assistant/sse_parser.dart';

Future<List<AssistantEvent>> parse(List<List<int>> chunks) =>
    parseAssistantStream(Stream.fromIterable(chunks)).toList();

List<int> b(String s) => utf8.encode(s);

void main() {
  group('parseSseLine', () {
    test('delta vira pedaço de texto, com os espaços intactos', () {
      final e = parseSseLine('data:{"delta":" olá "}');
      expect(e, isA<TextDelta>());
      expect((e as TextDelta).text, ' olá ');
    });

    test('data: com espaço depois dos dois pontos também vale', () {
      final e = parseSseLine('data: {"delta":"x"}');
      expect((e as TextDelta).text, 'x');
    });

    test('tool_start, tool_done e tool_error mapeiam o estado', () {
      ToolEvent tool(String ev) =>
          parseSseLine('data:{"event":"$ev","tool":"listFields"}') as ToolEvent;
      expect(tool('tool_start').state, ToolState.running);
      expect(tool('tool_done').state, ToolState.done);
      expect(tool('tool_error').state, ToolState.failed);
      expect(tool('tool_start').name, 'listFields');
    });

    test('ignora o que não é resposta: thinking, done, JSON ruim, sem data:, evento novo', () {
      expect(parseSseLine('data:{"event":"thinking"}'), isNull);
      expect(parseSseLine('data:{"event":"done"}'), isNull);
      expect(parseSseLine('data:{"event":"tool_start"}'), isNull);
      expect(parseSseLine('data:{"event":"tool_novo","tool":"x"}'), isNull);
      expect(parseSseLine('data:isto não é json'), isNull);
      expect(parseSseLine('data:[1,2]'), isNull);
      expect(parseSseLine('data:   '), isNull);
      expect(parseSseLine(': comentário'), isNull);
      expect(parseSseLine('event: message'), isNull);
      expect(parseSseLine(''), isNull);
    });
  });

  group('parseAssistantStream', () {
    test('acento partido entre dois pacotes não vira lixo', () async {
      final bytes = b('data:{"delta":"ação"}\n\n');
      final cut = bytes.indexOf(0xC3) + 1; // no meio do "ç"
      final events = await parse([bytes.sublist(0, cut), bytes.sublist(cut)]);
      expect((events.single as TextDelta).text, 'ação');
    });

    test('linha partida em vários pacotes só sai inteira', () async {
      final events = await parse([b('data:{"del'), b('ta":"ola'), b('"}\n')]);
      expect((events.single as TextDelta).text, 'ola');
    });

    test('vários eventos no mesmo pacote saem em ordem, com CRLF', () async {
      final events = await parse([
        b(
          'data:{"event":"tool_start","tool":"a"}\r\n\r\ndata:{"delta":"1"}\r\ndata:{"delta":"2"}\r\n',
        ),
      ]);
      expect(events.length, 3);
      expect(events[0], isA<ToolEvent>());
      expect((events[1] as TextDelta).text, '1');
      expect((events[2] as TextDelta).text, '2');
    });

    test(
      'a última linha sem quebra ainda conta quando o stream fecha',
      () async {
        final events = await parse([b('data:{"delta":"fim"}')]);
        expect((events.single as TextDelta).text, 'fim');
      },
    );

    test('bytes inválidos não derrubam o stream', () async {
      final events = await parse([
        [...b('data:{"delta":"a'), 0xFF, ...b('b"}\n')],
      ]);
      expect(events.single, isA<TextDelta>());
    });
  });
}
