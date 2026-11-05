/// Tradução de `SoilCalculationCsv.java` e dos registros de
/// `SoilCalculationDocument.java` (backend, módulos `reports` e `agrocalculator`).
///
/// CSV do histórico de cálculos do talhão, uma linha por valor: todos os métodos
/// cabem nas mesmas colunas e a tabela dinâmica do Excel faz o resto. Para o
/// Excel em pt-BR abrir sem configurar nada: separador ";", números já com
/// vírgula decimal e UTF-8 com BOM. Aspas e CRLF pela RFC 4180. Célula de texto
/// que começa com =, +, - ou @ ganha um apóstrofo na frente (OWASP, CSV
/// Injection): o nome do arquivo e o laboratório lido pela IA vêm de fora.
///
/// O documento (o cálculo gravado com rótulos pt-BR e os números na escala
/// gravada) é montado pelo `SoilCalculationDocumentAssembler` a partir do
/// snapshot salvo; aqui entra já pronto.
library;

import 'dart:convert';
import 'dart:typed_data';

import '../enums/agronomic_method.dart';

/// `SoilCalculationDocument.DocumentValue`: [unit] nula quando o valor não tem unidade.
class DocumentValue {
  const DocumentValue(this.label, this.value, this.unit);

  final String label;
  final String value;
  final String? unit;
}

/// `SoilCalculationDocument.DocumentStep`: [result] e [unit] nulos nos passos de decisão.
class DocumentStep {
  const DocumentStep(this.label, this.formula, this.substitution, this.result, this.unit, this.reference);

  final String label;
  final String formula;
  final String substitution;
  final String? result;
  final String? unit;
  final String? reference;
}

/// `SoilCalculationDocument`: o cálculo gravado como documento.
class SoilCalculationDocument {
  const SoilCalculationDocument({
    required this.id,
    required this.method,
    required this.methodName,
    this.fieldId,
    this.formula,
    this.source,
    this.assumptions,
    this.reportOrigin,
    this.createdAt,
    this.inputs = const [],
    this.results = const [],
    this.steps = const [],
    this.notes = const [],
  });

  final int id;
  final int? fieldId;
  final AgronomicMethod method;
  final String methodName;
  final String? formula;
  final String? source;

  /// Premissas do método no dia; nulas nos cálculos gravados antes da CALC-11.
  final List<String>? assumptions;

  /// Laudo e camada dos teores; nula com teores digitados ou antes da CALC-11.
  final String? reportOrigin;
  final DateTime? createdAt;
  final List<DocumentValue> inputs;
  final List<DocumentValue> results;
  final List<DocumentStep> steps;
  final List<String> notes;

  /// De onde vieram os teores, em texto. Sem origem e sem premissas é cálculo
  /// gravado antes da CALC-11 (não se sabe); sem origem com premissas, os teores
  /// foram digitados.
  String get reportOriginText {
    if (reportOrigin != null) return reportOrigin!;
    return assumptions == null
        ? 'Não registrado neste cálculo (gravado antes de o sistema guardar o laudo de origem)'
        : 'Teores digitados na calculadora, sem laudo vinculado';
  }
}

abstract final class SoilCalculationCsv {
  static const String _bom = '﻿';
  static const String _separator = ';';
  static const String _lineEnd = '\r\n';
  static final RegExp _ptBrNumber = RegExp(r'^(?:-?\d{1,3}(\.\d{3})*(,\d+)?|-?\d+(,\d+)?)$');
  static const List<String> _header = ['Data', 'Cálculo', 'Método', 'Tipo', 'Campo', 'Valor', 'Unidade'];

  /// O texto do CSV (com o BOM no começo).
  static String text(List<SoilCalculationDocument> documents) {
    final csv = StringBuffer(_bom);
    _line(csv, _header);
    for (final document in documents) {
      final date = document.createdAt == null ? '' : _dateTime(document.createdAt!);
      final key = [date, '${document.id}', document.methodName];
      _row(csv, key, 'origem', 'Laudo de origem', document.reportOriginText, null);
      for (final value in document.inputs) {
        _row(csv, key, 'entrada', value.label, value.value, value.unit);
      }
      for (final value in document.results) {
        _row(csv, key, 'resultado', value.label, value.value, value.unit);
      }
      for (final step in document.steps) {
        // Passo de decisão (indicação do gesso) não tem número: o motivo sai nas observações.
        if (step.result != null) _row(csv, key, 'passo da fita', step.label, step.result, step.unit);
      }
      for (final note in document.notes) {
        _row(csv, key, 'observação', 'Observação', note, null);
      }
    }
    return csv.toString();
  }

  /// Os bytes UTF-8 do arquivo, como o servidor entrega.
  static Uint8List write(List<SoilCalculationDocument> documents) => Uint8List.fromList(utf8.encode(text(documents)));

  static void _row(StringBuffer csv, List<String> key, String type, String field, String? value, String? unit) =>
      _line(csv, [key[0], key[1], key[2], type, field, value ?? '', unit ?? '']);

  static void _line(StringBuffer csv, List<String> cells) {
    csv
      ..write(cells.map(cell).join(_separator))
      ..write(_lineEnd);
  }

  /// Célula entre aspas (RFC 4180), com o apóstrofo contra fórmula; número pt-BR passa intacto.
  static String cell(String? value) {
    var text = value ?? '';
    if (text.isNotEmpty && '=+-@\t\r'.contains(text[0]) && !_ptBrNumber.hasMatch(text)) {
      text = "'$text";
    }
    return '"${text.replaceAll('"', '""')}"';
  }

  /// `dd/MM/yyyy HH:mm`.
  static String _dateTime(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year.toString().padLeft(4, '0')} ${two(d.hour)}:${two(d.minute)}';
  }
}
