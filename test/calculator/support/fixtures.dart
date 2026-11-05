import 'dart:convert';
import 'dart:io';

/// Lê um vetor de paridade de `test/fixtures/calculator/<name>.gz` (JSON
/// comprimido). Regerar: ver `test/fixtures/calculator/README.md`.
String readFixture(String name) =>
    utf8.decode(gzip.decode(File('test/fixtures/calculator/$name.gz').readAsBytesSync()));
