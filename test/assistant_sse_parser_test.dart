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

    test('tool_start lê label, loading e icon opcionais', () {
      final e =
          parseSseLine(
                'data:{"event":"tool_start","tool":"updateFarm","label":"Edição de fazenda","loading":"Preparando a edição da fazenda…","icon":"pencil"}',
              )
              as ToolEvent;
      expect(e.name, 'updateFarm');
      expect(e.label, 'Edição de fazenda');
      expect(e.loading, 'Preparando a edição da fazenda…');
      expect(e.icon, 'pencil');
    });

    test('evento sem os campos novos (servidor antigo) deixa tudo nulo', () {
      final e =
          parseSseLine('data:{"event":"tool_start","tool":"x"}') as ToolEvent;
      expect(e.label, isNull);
      expect(e.loading, isNull);
      expect(e.icon, isNull);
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

  group('eventos de cartão e de escolha', () {
    String pending({
      String id = 'a1',
      String type = 'UPDATE',
      Object? summary = const ['Nome: Ana → Bia'],
      Object? expiresAt = '2026-11-26T12:10:00Z',
      String link = '/fazendas/12',
    }) =>
        'data:${jsonEncode({'event': 'pending_action', 'id': id, 'type': type, 'summary': summary, 'link': link, 'expiresAt': expiresAt})}';

    test('pending_action vira o cartão com tipo, linhas e prazo', () {
      final e = parseSseLine(pending()) as PendingActionEvent;
      expect(e.action.id, 'a1');
      expect(e.action.type, PendingActionType.update);
      expect(e.action.summary, ['Nome: Ana → Bia']);
      expect(e.action.expiresAt, DateTime.utc(2026, 11, 26, 12, 10));
    });

    test('requiredInput DOCUMENT faz o cartão pedir o CPF/CNPJ', () {
      final line =
          'data:${jsonEncode({'event': 'pending_action', 'id': 'a2', 'type': 'CREATE', 'summary': ['Produtor: Ana Lima'], 'link': null, 'expiresAt': '2026-11-26T12:10:00Z', 'requiredInput': 'DOCUMENT'})}';
      final action = (parseSseLine(line) as PendingActionEvent).action;
      expect(action.needsDocument, isTrue);
      expect(action.toJson()['requiredInput'], 'DOCUMENT');
      expect(
        (parseSseLine(pending()) as PendingActionEvent).action.needsDocument,
        isFalse,
        reason: 'sem requiredInput, nenhum campo extra',
      );
    });

    test('os quatro tipos do servidor são conhecidos', () {
      PendingActionType of(String t) =>
          (parseSseLine(pending(type: t)) as PendingActionEvent).action.type;
      expect(of('CREATE'), PendingActionType.create);
      expect(of('UPDATE'), PendingActionType.update);
      expect(of('SCHEDULE'), PendingActionType.schedule);
      expect(of('RESCHEDULE'), PendingActionType.reschedule);
    });

    test(
      'pending_action malformado some: nunca um Confirmar sem id ou sem tipo',
      () {
        expect(parseSseLine(pending(id: '')), isNull);
        expect(parseSseLine(pending(type: 'DELETE')), isNull);
        expect(parseSseLine(pending(summary: 'texto')), isNull);
        expect(parseSseLine(pending(summary: [1, 2])), isNull);
        expect(parseSseLine(pending(expiresAt: 'ontem')), isNull);
        expect(parseSseLine(pending(expiresAt: null)), isNull);
      },
    );

    test('choices traz rótulo, valor e o detalhe só quando há', () {
      final e = parseSseLine(
        'data:${jsonEncode({
          'event': 'choices',
          'items': [
            {'label': 'Talhão 01', 'value': 'Conclua a pulverização do Talhão 01', 'detail': 'Soja, 12 ha'},
            {'label': 'Talhão 02', 'value': 'Conclua a pulverização do Talhão 02'},
            {'label': 'Talhão 03', 'value': 'x', 'detail': ''},
          ],
        })}',
      ) as ChoicesEvent;
      expect(e.items.map((c) => c.label), [
        'Talhão 01',
        'Talhão 02',
        'Talhão 03',
      ]);
      expect(e.items[0].value, 'Conclua a pulverização do Talhão 01');
      expect(e.items[0].detail, 'Soja, 12 ha');
      expect(e.items[1].detail, isNull);
      expect(e.items[2].detail, isNull);
    });

    test('choices descarta item incompleto e some quando não sobra nenhum', () {
      final partial = parseSseLine(
        'data:${jsonEncode({
          'event': 'choices',
          'items': [
            {'label': 'A'},
            {'label': 'B', 'value': 'b'},
            7,
            {'label': '', 'value': 'c'},
          ],
        })}',
      ) as ChoicesEvent;
      expect(partial.items.single.label, 'B');
      expect(
        parseSseLine('data:{"event":"choices","items":[{"label":"A"}]}'),
        isNull,
      );
      expect(parseSseLine('data:{"event":"choices","items":"x"}'), isNull);
      expect(parseSseLine('data:{"event":"choices"}'), isNull);
    });

    test('os eventos novos atravessam o stream na ordem em que chegam', () async {
      final events = await parse([
        b(
          '${pending()}\n\ndata:{"delta":"ok"}\n\ndata:{"event":"choices","items":[{"label":"A","value":"a"}]}\n',
        ),
      ]);
      expect(events[0], isA<PendingActionEvent>());
      expect(events[1], isA<TextDelta>());
      expect(events[2], isA<ChoicesEvent>());
    });
  });
}
