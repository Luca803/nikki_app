import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/util/atomic_file.dart';

void main() {
  test('writeAtomic replaces content and leaves no .tmp file', () async {
    final dir = await Directory.systemTemp.createTemp('nikki_atomic');
    addTearDown(() => dir.delete(recursive: true));
    final f = File('${dir.path}/data.bin');
    await writeAtomic(f, [1, 2, 3]);
    await writeAtomic(f, [4, 5]);
    expect(await f.readAsBytes(), [4, 5]);
    final names = dir.listSync().map((e) => e.path.split('/').last).toList();
    expect(names, ['data.bin']);
  });
}
