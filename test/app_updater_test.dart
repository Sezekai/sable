import 'package:flutter_test/flutter_test.dart';
import 'package:sable/core/app_updater.dart';

void main() {
  test('version comparison', () {
    expect(AppUpdater.newer('1.6.0', '1.5.3'), isTrue);
    expect(AppUpdater.newer('1.5.10', '1.5.9'), isTrue);
    expect(AppUpdater.newer('1.5.3', '1.5.3'), isFalse);
    expect(AppUpdater.newer('1.5.2', '1.5.3'), isFalse);
    expect(AppUpdater.newer('9.9.9', 'dev'), isFalse);
  });

  test('reads a GitHub release', () {
    final j = {
      'tag_name': 'v1.6.0',
      'html_url': 'https://github.com/Sezekai/sable/releases/tag/v1.6.0',
      'body': 'Sable 1.6.0',
      'assets': [
        {'name': 'Sable-v1.6.0-windows.zip', 'size': 20, 'digest': 'sha256:ABC', 'browser_download_url': 'https://x/w.zip'},
        {'name': 'Sable-v1.6.0-android.apk', 'size': 30, 'browser_download_url': 'https://x/a.apk'},
      ],
    };
    final w = AppUpdater.parseRelease(j, '-windows.zip');
    expect(w.version, '1.6.0');
    expect(w.asset, 'Sable-v1.6.0-windows.zip');
    expect(w.sha256, 'abc');
    expect(w.url, 'https://x/w.zip');
    final a = AppUpdater.parseRelease(j, '-android.apk');
    expect(a.size, 30);
    expect(a.sha256, isNull);
  });
}
