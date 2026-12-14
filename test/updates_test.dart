import 'package:flutter_test/flutter_test.dart';
import 'package:sable/core/updates.dart';

void main() {
  test('version comparison', () {
    expect(isNewer('1.5.3', '1.5.2'), isTrue);
    expect(isNewer('1.5.10', '1.5.9'), isTrue);
    expect(isNewer('2.0.0', '1.9.9'), isTrue);
    expect(isNewer('1.5.2', '1.5.2'), isFalse);
    expect(isNewer('1.5.1', '1.5.2'), isFalse);
    expect(isNewer('1.5.3', 'dev'), isFalse);
    expect(isNewer('v1.6.0', '1.5.9'), isTrue);
  });
}
