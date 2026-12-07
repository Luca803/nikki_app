import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // Flutter's template grants INTERNET only to debug and profile builds; the
  // release build needs it in the main manifest to reach the backup server.
  test('the main manifest requests the INTERNET permission', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(
      manifest,
      contains('<uses-permission android:name="android.permission.INTERNET"'),
    );
  });
}
