import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'engine/document/soil_calculation_csv.dart';

/// Marca impressa em toda página da prévia do aparelho.
const String onDevicePdfMark = 'Gerado no aparelho';

/// O que vem do cadastro (fazenda e talhão), já em texto; nulo sai "não informado".
class LocalPdfHeader {
  const LocalPdfHeader({this.farmName, this.farmLocation, this.fieldName, this.fieldArea, this.crop});

  final String? farmName;
  final String? farmLocation;
  final String? fieldName;
  final String? fieldArea;
  final String? crop;
}

/// Prévia em PDF de um cálculo gravado, montada no aparelho sem sinal.
///
/// Mesmo conteúdo do PDF do servidor (`SoilCalculationPdf`): identificação,
/// resultado, observações, entradas, fita, método e premissas. Não é o documento
/// oficial: toda página leva a marca [onDevicePdfMark], a data de geração e o
/// aviso de que o oficial sai do servidor quando houver sinal. O bloco de
/// assinatura do responsável técnico fica só no oficial.
abstract final class LocalCalculationPdf {
  static const PdfColor _ink = PdfColor.fromInt(0xFF1F2A24);
  static const PdfColor _muted = PdfColor.fromInt(0xFF5B6660);
  static const PdfColor _rule = PdfColor.fromInt(0xFFB9C2BC);

  static Future<Uint8List> build(
    SoilCalculationDocument document,
    LocalPdfHeader header, {
    required DateTime generatedAt,
    pw.Font? regularFont,
    pw.Font? boldFont,
  }) async {
    final regular = regularFont ?? pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Regular.ttf'));
    final bold = boldFont ?? pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Bold.ttf'));
    final generated = _dateTime(generatedAt);
    final pdf = pw.Document(
      title: 'Prévia da recomendação, cálculo ${document.id}',
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 40),
        maxPages: 200,
        header: (_) => _banner(generated),
        footer: (context) => _footer(context, generated),
        build: (_) => [
          pw.Text(document.methodName, style: pw.TextStyle(font: bold, fontSize: 18, color: _ink)),
          pw.SizedBox(height: 4),
          pw.Text(
            'Cálculo nº ${document.id}, gravado em '
            '${document.createdAt == null ? 'data não registrada' : _dateTime(document.createdAt!)}',
            style: const pw.TextStyle(fontSize: 10, color: _muted),
          ),
          pw.Divider(color: _rule),
          _section('Identificação', bold),
          _row('Fazenda', _join(header.farmName, header.farmLocation)),
          _row('Talhão', _join(header.fieldName, header.fieldArea)),
          _row('Cultura cadastrada', header.crop),
          _row('Origem dos teores', document.reportOriginText),
          if (document.results.isNotEmpty) ...[
            _section('Resultado', bold),
            for (final v in document.results) _row(v.label, _withUnit(v.value, v.unit), strong: true, bold: bold),
          ],
          if (document.notes.isNotEmpty) ...[
            _section('Observações', bold),
            for (final note in document.notes) _line('- $note'),
          ],
          _section('Entradas', bold),
          for (final v in document.inputs) _row(v.label, _withUnit(v.value, v.unit)),
          _section('Fita de cálculo', bold),
          ..._steps(document.steps, bold),
          _section('Método e fonte', bold),
          _row('Fórmula', document.formula),
          _row('Fonte', document.source),
          _section('Premissas do método', bold),
          if (document.assumptions == null)
            _line('Não registradas neste cálculo (gravado antes de o sistema guardar as premissas).')
          else
            for (final a in document.assumptions!) _line('- $a'),
        ],
      ),
    );
    return pdf.save();
  }

  /// No alto de toda página: a marca, a data e o aviso de que não é o oficial.
  static pw.Widget _banner(String generated) => pw.Container(
    margin: const pw.EdgeInsets.only(bottom: 10),
    padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    decoration: pw.BoxDecoration(border: pw.Border.all(color: _ink, width: 1)),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('$onDevicePdfMark, $generated', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _ink)),
        pw.Text(
          'Prévia para consulta no campo. O documento oficial sai do servidor quando houver sinal.',
          style: const pw.TextStyle(fontSize: 8, color: _muted),
        ),
      ],
    ),
  );

  static pw.Widget _footer(pw.Context context, String generated) => pw.Container(
    margin: const pw.EdgeInsets.only(top: 8),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text('SafraLogic, $onDevicePdfMark, $generated', style: const pw.TextStyle(fontSize: 8, color: _muted)),
        pw.Text('Página ${context.pageNumber} de ${context.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: _muted)),
      ],
    ),
  );

  static pw.Widget _section(String title, pw.Font bold) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 12, bottom: 4),
    child: pw.Text(title, style: pw.TextStyle(font: bold, fontSize: 13, color: _ink)),
  );

  static pw.Widget _row(String label, String? value, {bool strong = false, pw.Font? bold}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(width: 190, child: pw.Text(label, style: const pw.TextStyle(fontSize: 10, color: _muted))),
        pw.Expanded(
          child: pw.Text(
            value == null || value.trim().isEmpty ? 'não informado' : value,
            style: pw.TextStyle(font: strong ? bold : null, fontSize: strong ? 11 : 10, color: _ink),
          ),
        ),
      ],
    ),
  );

  static pw.Widget _line(String text, {double indent = 0, double size = 10}) => pw.Padding(
    padding: pw.EdgeInsets.only(left: indent, top: 1.5, bottom: 1.5),
    child: pw.Text(text, style: pw.TextStyle(fontSize: size, color: _ink)),
  );

  static List<pw.Widget> _steps(List<DocumentStep> steps, pw.Font bold) {
    if (steps.isEmpty) return [_line('Este cálculo não tem fita gravada.')];
    return [
      for (final (i, step) in steps.indexed)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 3),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                '${i + 1}. ${step.label}${step.result == null ? '' : ': ${_withUnit(step.result!, step.unit)}'}',
                style: pw.TextStyle(font: bold, fontSize: 10, color: _ink),
              ),
              _line('Fórmula: ${step.formula}', indent: 16, size: 9),
              _line('Com os números: ${step.substitution}', indent: 16, size: 9),
              if (step.reference != null) _line('Fonte: ${step.reference}', indent: 16, size: 9),
            ],
          ),
        ),
    ];
  }

  /// "1,10 t/ha"; o % encosta no número, como no visor ("100%").
  static String _withUnit(String value, String? unit) {
    if (unit == null || unit.trim().isEmpty) return value;
    return unit.startsWith('%') ? '$value$unit' : '$value $unit';
  }

  static String? _join(String? first, String? second) {
    final a = first?.trim() ?? '';
    final b = second?.trim() ?? '';
    if (b.isEmpty) return a.isEmpty ? null : a;
    return a.isEmpty ? b : '$a, $b';
  }

  /// `dd/MM/yyyy HH:mm`.
  static String _dateTime(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year.toString().padLeft(4, '0')} ${two(d.hour)}:${two(d.minute)}';
  }
}
