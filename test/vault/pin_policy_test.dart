import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/vault/pin_policy.dart';

void main() {
  test('isValidPin', () {
    expect(minPinLength, 6);
    expect(isValidPin('123456'), true);
    expect(isValidPin('12345'), false);
    expect(isValidPin('1234'), false);
    expect(isValidPin('12a456'), false);
    expect(isValidPin('12345678'), true);
    expect(isValidPin(''), false);
    expect(isValidPin(' 123456'), false);
    expect(isValidPin('123456\n'), false);
  });

  test('lockoutFor table', () {
    expect(lockoutFor(0), Duration.zero);
    expect(lockoutFor(4), Duration.zero);
    expect(lockoutFor(5), const Duration(seconds: 30));
    expect(lockoutFor(6), const Duration(seconds: 60));
    expect(lockoutFor(7), const Duration(seconds: 120));
    expect(lockoutFor(11), const Duration(seconds: 1920));
    expect(lockoutFor(12), const Duration(hours: 1));
    expect(lockoutFor(40), const Duration(hours: 1));
    expect(lockoutFor(1000000), const Duration(hours: 1));
  });
}
