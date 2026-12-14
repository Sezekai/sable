import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import 'log.dart';

/// This copy of Sable's version (set when it's built; "dev" otherwise).
const appVersion = String.fromEnvironment('SABLE_VERSION', defaultValue: 'dev');

/// Is version [a] newer than [b]? ("1.5.10" > "1.5.9"; "dev" is never newer or older.)
bool isNewer(String a, String b) {
  List<int>? parts(String v) {
    final m = RegExp(r'(\d+)\.(\d+)\.(\d+)').firstMatch(v);
    return m == null ? null : [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];
  }

  final x = parts(a), y = parts(b);
  if (x == null || y == null) return false;
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i] > y[i];
  }
  return false;
}

/// Looks for a newer Sable on GitHub (the releases page has the PC zip and the
/// phone app). Nothing is downloaded: the Update button opens that page.
class Updates extends ChangeNotifier {
  Updates._();
  static final I = Updates._();

  static const repo = 'Sezekai/sable';
  static const releasesPage = 'https://github.com/$repo/releases/latest';

  String? latest;
  String page = releasesPage;
  bool checking = false;
  String? problem;
  DateTime? checkedAt;

  /// The banner was closed for this run.
  bool dismissed = false;

  void dismiss() {
    dismissed = true;
    notifyListeners();
  }

  bool get available => latest != null && isNewer(latest!, appVersion);

  Future<void> check() async {
    if (checking) return;
    checking = true;
    problem = null;
    notifyListeners();
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await c.getUrl(Uri.parse('https://api.github.com/repos/$repo/releases/latest'));
      req.headers.set(HttpHeaders.userAgentHeader, 'Sable/$appVersion');
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      final res = await req.close().timeout(const Duration(seconds: 20));
      final body = await utf8.decoder.bind(res).join();
      if (res.statusCode != 200) throw HttpException('GitHub answered ${res.statusCode}');
      final j = jsonDecode(body) as Map<String, dynamic>;
      latest = (j['tag_name'] as String? ?? '').replaceFirst(RegExp('^v'), '');
      page = j['html_url'] as String? ?? releasesPage;
      checkedAt = DateTime.now();
      if (available) AppLog.I.info('Sable $latest is available (this is $appVersion)');
    } catch (e) {
      problem = 'Couldn\'t check for updates: $e';
      AppLog.I.warn(problem!);
    } finally {
      c.close(force: true);
      checking = false;
      notifyListeners();
    }
  }

  /// Opens the release's page in the browser, to download it from there.
  Future<void> openPage() => launchUrl(Uri.parse(page), mode: LaunchMode.externalApplication);
}
