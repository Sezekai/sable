import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;

import 'db.dart';
import 'jobs.dart';
import 'library.dart';
import 'log.dart';
import 'paths.dart';

/// Covers picked by hand: saved in the covers folder as custom-<hash>.jpg.
class CustomCovers {
  /// Saves a picture (any common format) as a cover and returns its key, or
  /// null if it isn't a picture.
  static Future<String?> save(Uint8List bytes) async {
    final im = img.decodeImage(bytes);
    if (im == null) return null;
    // Big enough for the largest cover on screen, small enough to sync quickly.
    final small = im.height > 900 ? img.copyResize(im, height: 900, interpolation: img.Interpolation.average) : im;
    final jpg = Uint8List.fromList(img.encodeJpg(small, quality: 88));
    final key = 'custom-${sha1.convert(jpg).toString().substring(0, 20)}';
    await writeFileSafely(Covers.I.fileForFp(key), jpg);
    return key;
  }

  /// A picture from the web (an image address that was copied).
  static Future<String?> fromUrl(String url) async {
    final u = Uri.tryParse(url.trim());
    if (u == null || !(u.scheme == 'http' || u.scheme == 'https')) return null;
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await c.getUrl(u);
      req.headers.set(HttpHeaders.userAgentHeader, 'Mozilla/5.0 Sable');
      final res = await req.close();
      if (res.statusCode != 200) return null;
      final b = BytesBuilder(copy: false);
      await for (final chunk in res) {
        b.add(chunk);
      }
      return await save(b.takeBytes());
    } catch (_) {
      return null;
    } finally {
      c.close(force: true);
    }
  }
}

/// Finds book descriptions online: Apple Books, Google Books, then Open Library.
/// Nothing is sent but the title and author.
class Lookup {
  static const _ua = 'Sable book reader (personal library)';

  /// Sources that answered "too many requests" are left alone for a while.
  static final Map<String, DateTime> _restUntil = {};
  static bool _resting(String host) => _restUntil[host]?.isAfter(DateTime.now()) ?? false;

  static Future<Map<String, dynamic>?> _getJson(String url, {bool force = false}) async {
    final host = Uri.parse(url).host;
    if (!force && _resting(host)) return null;
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await c.getUrl(Uri.parse(url));
      req.headers.set(HttpHeaders.userAgentHeader, _ua);
      final res = await req.close().timeout(const Duration(seconds: 20));
      if (res.statusCode == 429 || res.statusCode == 403) {
        // Free lookups are limited; try this source again in a while.
        _restUntil[host] = DateTime.now().add(const Duration(minutes: 15));
        AppLog.I.info('Descriptions: $host is busy (${res.statusCode}), using the other sources for now');
        await res.drain<void>();
        return null;
      }
      if (res.statusCode != 200) {
        await res.drain<void>();
        return null;
      }
      final body = await utf8.decoder.bind(res).join();
      return (jsonDecode(body) as Map).cast<String, dynamic>();
    } catch (_) {
      return null;
    } finally {
      c.close(force: true);
    }
  }

  /// A title boiled down: lower case, no brackets, "volume" as "vol".
  static String _norm(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ')
      .replaceAll(RegExp(r'\bvolume\b'), 'vol')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();

  static String? _volNo(String n) => RegExp(r'\bvol (\d+)\b').firstMatch(n)?.group(1) ?? RegExp(r'\b(\d+)$').firstMatch(n)?.group(1);
  static String _base(String n) =>
      n.replaceAll(RegExp(r'\bvol \d+\b'), ' ').replaceAll(RegExp(r'\b\d+$'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Do the found title and the book's title look like the same book
  /// (and the same volume, when both have a number)?
  static bool sameTitle(String found, String wanted) {
    final a = _norm(found), b = _norm(wanted);
    if (a.isEmpty || b.isEmpty) return false;
    final va = _volNo(a), vb = _volNo(b);
    if (va != null && vb != null && va != vb) return false;
    final ba = _base(a), bb = _base(b);
    if (ba.isEmpty || bb.isEmpty) return false;
    return ba == bb || ba.contains(bb) || bb.contains(ba);
  }

  /// Picks a description out of an Apple Books search answer.
  static String? fromApple(Map<String, dynamic> j, String title) {
    for (final it in (j['results'] as List? ?? const [])) {
      final m = it as Map;
      final d = m['description'] as String?;
      if (d != null && d.trim().length > 40 && sameTitle('${m['trackName'] ?? ''}', title)) return clean(d);
    }
    return null;
  }

  /// Plain text from the HTML some descriptions come as.
  static String clean(String s) {
    var t = s
        .replaceAll(RegExp(r'<\s*br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'</p>\s*<p[^>]*>', caseSensitive: false), '\n\n')
        .replaceAll(RegExp(r'<[^>]+>'), '');
    t = t
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&nbsp;', ' ');
    return t.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  /// Picks a description out of a Google Books answer.
  static String? fromGoogle(Map<String, dynamic> j, String title) {
    for (final it in (j['items'] as List? ?? const [])) {
      final vi = (it as Map)['volumeInfo'] as Map? ?? const {};
      final t = '${vi['title'] ?? ''} ${vi['subtitle'] ?? ''}';
      final d = vi['description'] as String?;
      if (d != null && d.trim().length > 40 && sameTitle(t, title)) return clean(d);
    }
    return null;
  }

  static String? fromOpenLibraryWork(Map<String, dynamic> j) {
    final d = j['description'];
    final s = d is String ? d : (d is Map ? d['value'] as String? : null);
    if (s == null || s.trim().length < 40) return null;
    // Open Library sometimes adds a source list after a line of dashes.
    return clean(s.split(RegExp(r'\n-{3,}')).first);
  }

  /// Everything the chosen services find for a title (asked for by hand, so
  /// a service that was busy is asked again). Best matches first.
  static Future<List<Found>> search(String title, String? author, {FindSource source = FindSource.all, bool covers = false}) async {
    final t = title.trim();
    if (t.isEmpty) return [];
    final a = (author ?? '').trim();
    final q = a.isEmpty ? t : '$t $a';
    final out = <Found>[];
    final jobs = <Future<void>>[];
    if (source == FindSource.all || source == FindSource.apple) {
      jobs.add(() async {
        final j = await _getJson(
          'https://itunes.apple.com/search?media=ebook&entity=ebook&limit=20&term=${Uri.encodeQueryComponent(q)}',
          force: true,
        );
        for (final it in (j?['results'] as List? ?? const [])) {
          final m = it as Map;
          final art = m['artworkUrl100'] as String?;
          final d = m['description'] as String?;
          out.add(
            Found(
              'Apple Books',
              '${m['trackName'] ?? ''}',
              '${m['artistName'] ?? ''}',
              text: d == null || d.trim().length < 40 ? null : clean(d),
              image: art?.replaceAll(RegExp(r'\d+x\d+bb'), '1400x1400bb'),
              thumb: art?.replaceAll(RegExp(r'\d+x\d+bb'), '300x300bb'),
            ),
          );
        }
      }());
    }
    if (source == FindSource.all || source == FindSource.google) {
      jobs.add(() async {
        final gq =
            'intitle:${Uri.encodeQueryComponent(t)}${a.isEmpty ? '' : '+inauthor:${Uri.encodeQueryComponent(a.split(RegExp(r'[,&;]')).first.trim())}'}';
        final j = await _getJson('https://www.googleapis.com/books/v1/volumes?q=$gq&maxResults=20&printType=books', force: true);
        for (final it in (j?['items'] as List? ?? const [])) {
          final vi = (it as Map)['volumeInfo'] as Map? ?? const {};
          final links = vi['imageLinks'] as Map? ?? const {};
          final th = (links['thumbnail'] as String?)?.replaceFirst('http://', 'https://').replaceAll('&edge=curl', '');
          final d = vi['description'] as String?;
          out.add(
            Found(
              'Google Books',
              '${vi['title'] ?? ''}${vi['subtitle'] == null ? '' : ': ${vi['subtitle']}'}',
              ((vi['authors'] as List?) ?? const []).join(', '),
              text: d == null || d.trim().length < 40 ? null : clean(d),
              image: th?.replaceAll('zoom=1', 'zoom=0'),
              thumb: th,
            ),
          );
        }
      }());
    }
    if (source == FindSource.all || source == FindSource.openLibrary) {
      jobs.add(() async {
        final j = await _getJson(
          'https://openlibrary.org/search.json?title=${Uri.encodeQueryComponent(t)}'
          '${a.isEmpty ? '' : '&author=${Uri.encodeQueryComponent(a)}'}&limit=12&fields=key,title,author_name,cover_i',
          force: true,
        );
        var works = 0;
        for (final doc in (j?['docs'] as List? ?? const [])) {
          final m = doc as Map;
          final cover = m['cover_i'];
          String? text;
          if (!covers && works < 5) {
            works++;
            final w = await _getJson('https://openlibrary.org${m['key']}.json', force: true);
            text = w == null ? null : fromOpenLibraryWork(w);
          }
          out.add(
            Found(
              'Open Library',
              '${m['title'] ?? ''}',
              ((m['author_name'] as List?) ?? const []).join(', '),
              text: text,
              image: cover == null ? null : 'https://covers.openlibrary.org/b/id/$cover-L.jpg',
              thumb: cover == null ? null : 'https://covers.openlibrary.org/b/id/$cover-M.jpg',
            ),
          );
        }
      }());
    }
    await Future.wait(jobs);
    final keep = out.where((f) => covers ? f.image != null : f.text != null).toList();
    // Same title first (and the same volume), then the rest as found.
    final good = keep.where((f) => sameTitle(f.title, t)).toList();
    return [...good, ...keep.where((f) => !good.contains(f))];
  }

  /// Apple Books first (good for light novels), then Google Books, then Open Library.
  static Future<String?> description(String title, String? author) async {
    final t = title.trim();
    if (t.isEmpty) return null;
    final a = (author ?? '').split(RegExp(r'[,&;]')).first.trim();
    final apple = await _getJson(
      'https://itunes.apple.com/search?media=ebook&entity=ebook&limit=15&term='
      '${Uri.encodeQueryComponent(a.isEmpty ? t : '$t $a')}',
    );
    var d = apple == null ? null : fromApple(apple, t);
    if (d == null && a.isNotEmpty) {
      // Authors are often written differently: the title alone.
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      final again = await _getJson('https://itunes.apple.com/search?media=ebook&entity=ebook&limit=15&term=${Uri.encodeQueryComponent(t)}');
      d = again == null ? null : fromApple(again, t);
    }
    if (d != null) return d;
    final q = 'intitle:${Uri.encodeQueryComponent(t)}${a.isEmpty ? '' : '+inauthor:${Uri.encodeQueryComponent(a)}'}';
    final g = await _getJson('https://www.googleapis.com/books/v1/volumes?q=$q&maxResults=8&printType=books');
    d = g == null ? null : fromGoogle(g, t);
    if (d != null) return d;
    final s = await _getJson(
      'https://openlibrary.org/search.json?title=${Uri.encodeQueryComponent(t)}'
      '${a.isEmpty ? '' : '&author=${Uri.encodeQueryComponent(a)}'}&limit=3&fields=key,title',
    );
    for (final doc in (s?['docs'] as List? ?? const [])) {
      final m = doc as Map;
      if (!sameTitle('${m['title'] ?? ''}', t)) continue;
      final w = await _getJson('https://openlibrary.org${m['key']}.json');
      final d = w == null ? null : fromOpenLibraryWork(w);
      if (d != null) return d;
    }
    return null;
  }

  static const jobName = 'Finding descriptions';

  /// Looks up descriptions for these books and series (those without one),
  /// as a job with its progress.
  static void run({List<Volume> volumes = const [], List<SeriesEntry> series = const [], bool onlyMissing = true}) {
    final vs = [
      for (final v in volumes)
        if (!onlyMissing || v.primary.shownDescription == null) v,
    ];
    final ss = [
      for (final s in series)
        if (!onlyMissing || Library.I.infoFor(s.key).shownDescription == null) s,
    ];
    if (vs.isEmpty && ss.isEmpty) return;
    Jobs.I.add(
      Job(jobName, (job) async {
        final total = vs.length + ss.length;
        var done = 0, found = 0;
        job.progress(0, total: total, detail: 'books');
        // Apple allows about 20 searches a minute.
        Future<void> pause() => Future<void>.delayed(const Duration(milliseconds: 1500));
        for (final s in ss) {
          if (!await job.checkpoint()) break;
          final first = s.volumes.first.primary;
          var d = await description(s.label, first.displayAuthor);
          // No description for the series itself: the first book's will do.
          d ??= first.shownDescription;
          if (d != null) {
            final info = Library.I.infoFor(s.key)..foundDescription = d;
            Db.I.saveSeriesInfo(info);
            found++;
          }
          job.progress(++done, detail: s.label);
          await pause();
        }
        for (final v in vs) {
          if (!await job.checkpoint()) break;
          final b = v.primary;
          final d = await description(b.displayTitle, b.displayAuthor);
          if (d != null) {
            for (final f in v.files) {
              f.foundDescription = d;
              Db.I.updateExtras(f);
            }
            found++;
          }
          job.progress(++done, detail: b.displayTitle);
          await pause();
        }
        AppLog.I.info('Descriptions: found $found of $total');
        Library.I.changed();
        return 'Found $found description${found == 1 ? '' : 's'} of $total';
      }),
    );
  }
}

/// Where to look things up.
enum FindSource {
  all('Everywhere'),
  apple('Apple Books'),
  google('Google Books'),
  openLibrary('Open Library');

  const FindSource(this.label);
  final String label;
}

/// One search result: a description or a cover, and where it came from.
class Found {
  Found(this.source, this.title, this.author, {this.text, this.image, this.thumb});
  final String source;
  final String title;
  final String author;
  final String? text;
  final String? image;
  final String? thumb;
}
