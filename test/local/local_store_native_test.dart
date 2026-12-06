import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:garaj/core/data/local/local_store_native.dart';

void main() {
  test('two connections write the same account file concurrently', () async {
    final dir = await Directory.systemTemp.createTemp('garaj_store_');
    addTearDown(() => dir.delete(recursive: true));
    // Two stores opening a fresh file at the same time, then writing at once.
    final first = openStoreAt(dir);
    final second = openStoreAt(dir);
    addTearDown(second.close);
    addTearDown(first.close);
    await Future.wait([
      for (var i = 0; i < 40; i++) ...[
        first.write('garage', {'revision': i}),
        second.write('entry:$i', {'id': i}),
      ],
    ]);
    expect((await second.read('garage'))?['revision'], isA<int>());
    for (var i = 0; i < 40; i++) {
      expect((await first.read('entry:$i'))?['id'], i);
    }
  });
}
