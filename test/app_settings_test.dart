import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safralogic_mobile/core/storage/json_store.dart';
import 'package:safralogic_mobile/features/settings/app_settings.dart';

void main() {
  test('a preferência sobrevive a reabrir o app', () async {
    final dir = await Directory.systemTemp.createTemp('settings');
    addTearDown(() => dir.delete(recursive: true));
    final store = JsonStore(() async => dir);

    final first = AppSettings(store);
    await first.load();
    expect(first.reducedMotion, isFalse);
    await first.setReducedMotion(true);

    final reopened = AppSettings(store);
    await reopened.load();
    expect(reopened.reducedMotion, isTrue);
  });
}
