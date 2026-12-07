import 'dart:io';

import '../crypto/random.dart';

/// Writes [bytes] to a temp file next to [file], flushes, then renames it over
/// the target. The temp file is removed if anything fails.
Future<void> writeAtomic(File file, List<int> bytes) async {
  final hex = randomBytes(8)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  final base = file.uri.pathSegments.last;
  final tmp = File(
    '${file.parent.path}${Platform.pathSeparator}$base.$hex.tmp',
  );
  try {
    final raf = await tmp.open(mode: FileMode.write);
    try {
      await raf.writeFrom(bytes);
      await raf.flush();
    } finally {
      await raf.close();
    }
    await tmp.rename(file.path);
  } catch (_) {
    try {
      if (await tmp.exists()) await tmp.delete();
    } catch (_) {}
    rethrow;
  }
}
