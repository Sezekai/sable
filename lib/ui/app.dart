// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Title;
import 'package:window_manager/window_manager.dart';

import '../core/jobs.dart';
import '../core/library.dart';
import '../core/log.dart';
import '../core/platform.dart';
import '../core/settings.dart';
import 'book_page.dart';
import 'history_page.dart';
import 'library_page.dart';
import 'look.dart';
import 'phone.dart';
import 'settings_page.dart';
import 'stats_page.dart';
import 'update_ui.dart';
import 'widgets.dart';

enum PageId { library, history, stats, downloads, settings }

/// Where the app is: which screen, which section, what's open.
class Nav extends ChangeNotifier {
  Nav._();
  static final Nav I = Nav._();

  PageId page = PageId.library;

  /// The book or series page open over the library (a volume key or series key).
  String? detail;
  bool detailIsSeries = false;
  bool railHidden = false;
  bool panelsHidden = false;
  bool logOpen = false;
  bool keysOpen = false;
  DateTime _keysAt = DateTime(0);
  bool fullScreen = false;
  bool readerOpen = false;

  /// Started with a book file: the library stays out of sight until the reader is up.
  bool booting = false;
  final FocusNode searchFocus = FocusNode();

  // Where you've been, for the mouse's back and forward buttons.
  final List<(PageId, String?, bool)> _back = [];
  final List<(PageId, String?, bool)> _forward = [];
  (PageId, String?, bool) get _here => (page, detail, detailIsSeries);

  void _remember() {
    if (_back.isNotEmpty && _back.last == _here) return;
    _back.add(_here);
    if (_back.length > 100) _back.removeAt(0);
    _forward.clear();
  }

  void _restore((PageId, String?, bool) s) {
    page = s.$1;
    detail = s.$2;
    detailIsSeries = s.$3;
    _atTop();
    notifyListeners();
  }

  // Back only steps through books and series: once you're on a main page
  // (the library, history, stats…) there's nothing further back.
  void _atTop() {
    if (detail == null) _back.clear();
  }

  bool get canGoBack => _back.isNotEmpty;
  bool get canGoForward => _forward.isNotEmpty;

  void back() {
    if (_back.isEmpty) return;
    _forward.add(_here);
    _restore(_back.removeLast());
  }

  void forward() {
    if (_forward.isEmpty) return;
    _back.add(_here);
    _restore(_forward.removeLast());
  }

  void go(PageId p) {
    if (p == page && (p != PageId.library || detail == null)) return;
    page = p;
    detail = null;
    _back.clear();
    _forward.clear();
    notifyListeners();
  }

  void openEntry(Entry e) {
    _remember();
    page = PageId.library;
    if (e is SeriesEntry) {
      detail = e.key;
      detailIsSeries = true;
    } else {
      detail = e.cover.key;
      detailIsSeries = false;
    }
    notifyListeners();
  }

  void openVolume(Volume v) {
    _remember();
    page = PageId.library;
    detail = v.key;
    detailIsSeries = false;
    notifyListeners();
  }

  /// The series page under a new key (renamed), without adding to Back.
  void replaceSeriesKey(String key) {
    detail = key;
    detailIsSeries = true;
    notifyListeners();
  }

  void openSeriesKey(String key) {
    _remember();
    page = PageId.library;
    detail = key;
    detailIsSeries = true;
    notifyListeners();
  }

  void closeDetail() {
    if (detail == null) return;
    _forward.add(_here);
    detail = null;
    _atTop();
    notifyListeners();
  }

  void toggle(String what) {
    switch (what) {
      case 'rail':
        railHidden = !railHidden;
        Settings.I.windowState['railHidden'] = railHidden;
        Settings.I.save();
      case 'panels':
        panelsHidden = !panelsHidden;
      case 'log':
        logOpen = !logOpen;
      case 'keys':
        // The same K can reach the app twice (from the book page and the keyboard).
        final now = DateTime.now();
        if (now.difference(_keysAt) < const Duration(milliseconds: 150)) return;
        _keysAt = now;
        keysOpen = !keysOpen;
    }
    notifyListeners();
  }

  Future<void> toggleFullScreen() async {
    fullScreen = !fullScreen;
    try {
      if (isDesktop) {
        await windowManager.setFullScreen(fullScreen);
      } else {
        await SystemChrome.setEnabledSystemUIMode(fullScreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
      }
    } catch (_) {}
    notifyListeners();
  }

  void changed() => notifyListeners();

  String get screenName => switch (page) {
    PageId.library => detail == null ? 'Library' : (detailIsSeries ? 'Series' : 'Book'),
    PageId.history => 'History',
    PageId.stats => 'Stats',
    PageId.downloads => 'Downloads',
    PageId.settings => 'Settings',
  };
}

final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();

class SableApp extends StatelessWidget {
  const SableApp({super.key, this.home});
  final Widget? home;
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Look.I,
      builder: (_, _) => MaterialApp(
        navigatorKey: navKey,
        debugShowCheckedModeBanner: false,
        title: 'Sable',
        theme: Look.I.themeData(),
        // The shortcuts popup sits over everything: the library, the reader and dialogs.
        builder: (context, child) => UiScale(
          scale: Look.I.appScale,
          child: ListenableBuilder(
            listenable: Nav.I,
            builder: (_, _) => Stack(
              children: [
                Positioned.fill(child: child ?? const SizedBox()),
                if (Nav.I.keysOpen) const KeysPopup(),
              ],
            ),
          ),
        ),
        home: home ?? const Shell(),
      ),
    );
  }
}

bool get typingInField {
  final f = FocusManager.instance.primaryFocus;
  final ctx = f?.context;
  if (ctx == null) return false;
  return ctx.widget is EditableText ||
      ctx.findAncestorWidgetOfExactType<EditableText>() != null ||
      ctx.findAncestorStateOfType<EditableTextState>() != null;
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final FocusNode _focus = FocusNode(debugLabel: 'shell');

  @override
  void initState() {
    super.initState();
    Nav.I.railHidden = Settings.I.windowState['railHidden'] == true;
    AppLog.I.addListener(_onLog);
    HardwareKeyboard.instance.addHandler(_globalKey);
  }

  /// K shows the shortcuts on every screen, over the reader and dialogs too.
  bool _globalKey(KeyEvent e) {
    if (e is! KeyDownEvent) return Nav.I.keysOpen;
    final k = e.logicalKey;
    final kb = HardwareKeyboard.instance;
    if (Nav.I.keysOpen) {
      if (k == LogicalKeyboardKey.keyK || k == LogicalKeyboardKey.escape) Nav.I.toggle('keys');
      return true; // nothing else happens while the shortcuts are showing
    }
    // Ctrl+W closes Sable (on any screen, the reader too).
    if (k == LogicalKeyboardKey.keyW && kb.isControlPressed && isDesktop) {
      windowManager.close();
      return true;
    }
    if (k == LogicalKeyboardKey.keyK && !typingInField && !kb.isControlPressed && !kb.isAltPressed && !kb.isMetaPressed) {
      Nav.I.toggle('keys');
      return true;
    }
    return false;
  }

  int _seenErrors = 0;
  void _onLog() {
    if (AppLog.I.errorCount > _seenErrors) {
      _seenErrors = AppLog.I.errorCount;
      if (!Nav.I.logOpen) {
        Nav.I.logOpen = true;
        Nav.I.changed();
      }
    }
  }

  @override
  void dispose() {
    AppLog.I.removeListener(_onLog);
    HardwareKeyboard.instance.removeHandler(_globalKey);
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (Nav.I.readerOpen) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final ctrl = HardwareKeyboard.instance.isControlPressed;
    if (k == LogicalKeyboardKey.escape) {
      if (Nav.I.keysOpen) {
        Nav.I.toggle('keys');
      } else if (Nav.I.page == PageId.library && Nav.I.detail != null && !typingInField) {
        Nav.I.closeDetail();
      } else if (Nav.I.panelsHidden) {
        Nav.I.toggle('panels');
      } else if (Nav.I.fullScreen) {
        Nav.I.toggleFullScreen();
      } else if (Nav.I.logOpen) {
        Nav.I.toggle('log');
      } else if (typingInField) {
        FocusScope.of(context).unfocus();
      } else {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.f11) {
      Nav.I.toggleFullScreen();
      return KeyEventResult.handled;
    }
    if (ctrl && k == LogicalKeyboardKey.keyF) {
      Nav.I.closeDetail();
      Nav.I.go(PageId.library);
      WidgetsBinding.instance.addPostFrameCallback((_) => Nav.I.searchFocus.requestFocus());
      return KeyEventResult.handled;
    }
    if (typingInField || ctrl || DateTime.now().difference(lastTyped) < const Duration(milliseconds: 1500)) return KeyEventResult.ignored;
    if (Nav.I.keysOpen && k != LogicalKeyboardKey.keyK) return KeyEventResult.handled;
    switch (k) {
      case LogicalKeyboardKey.keyK:
        Nav.I.toggle('keys');
      case LogicalKeyboardKey.slash:
        Nav.I.closeDetail();
        Nav.I.go(PageId.library);
        WidgetsBinding.instance.addPostFrameCallback((_) => Nav.I.searchFocus.requestFocus());
      case LogicalKeyboardKey.keyF:
        Nav.I.toggleFullScreen();
      case LogicalKeyboardKey.keyH:
        Nav.I.toggle('panels');
      case LogicalKeyboardKey.keyL:
        Nav.I.toggle('log');
      case LogicalKeyboardKey.keyM:
        Nav.I.toggle('rail');
      case LogicalKeyboardKey.keyS:
        Nav.I.go(PageId.settings);
      case LogicalKeyboardKey.backspace:
        if (Nav.I.detail == null) return KeyEventResult.ignored;
        Nav.I.closeDetail();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    if (isPhone) return const PhoneShell();
    if (Nav.I.booting) {
      return ListenableBuilder(
        listenable: Nav.I,
        builder: (context, _) => Nav.I.booting ? ColoredBox(color: Look.I.t.pageBg) : const Shell(),
      );
    }
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Listener(
        // The mouse's back and forward buttons move through where you've been.
        onPointerDown: (e) {
          if (Nav.I.readerOpen) return;
          if (e.buttons & kBackMouseButton != 0) Nav.I.back();
          if (e.buttons & kForwardMouseButton != 0) Nav.I.forward();
        },
        child: ListenableBuilder(
          listenable: Nav.I,
          builder: (context, _) {
            final nav = Nav.I;
            return Scaffold(
              backgroundColor: tk.ground,
              body: Stack(
                children: [
                  if (lk.starlight) const Positioned.fill(child: StarField()),
                  Column(
                    children: [
                      if (!nav.fullScreen) const TitleBar(),
                      Expanded(
                        child: Row(
                          children: [
                            if (!nav.railHidden && !nav.panelsHidden) ...[
                              const Rail(),
                              // A line between the side menu and the page.
                              Container(width: 1, color: tk.line),
                            ],
                            Expanded(child: _content(nav)),
                          ],
                        ),
                      ),
                      const UpdateBanner(),
                      if (!nav.panelsHidden) const StatusBar(),
                    ],
                  ),
                  if (nav.logOpen) const Positioned(left: 0, right: 0, bottom: 36, child: LogDrawer()),
                  const ToastLayer(),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _content(Nav nav) {
    switch (nav.page) {
      case PageId.library:
        if (nav.detail != null) {
          return nav.detailIsSeries
              ? SeriesPage(key: ValueKey('s${nav.detail}'), seriesKey: nav.detail!)
              : BookPage(key: ValueKey('b${nav.detail}'), volumeKey: nav.detail!);
        }
        return const LibraryPage();
      case PageId.history:
        return const HistoryPage();
      case PageId.stats:
        return const StatsPage();
      case PageId.downloads:
        return const SettingsPage();
      case PageId.settings:
        return const SettingsPage();
    }
  }
}

// ---------------- title bar ----------------

class TitleBar extends StatelessWidget {
  const TitleBar({super.key, this.label});

  /// What's shown after "Sable" (the reader: the book's title).
  final String? label;
  @override
  Widget build(BuildContext context) {
    final isDesktop = Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    final bar = Container(
      height: 28,
      decoration: BoxDecoration(
        color: lk.starlight ? Colors.transparent : tk.ground,
        border: Border(bottom: BorderSide(color: tk.line)),
      ),
      child: Row(
        children: [
          const SizedBox(width: 12),
          Text('Sable', style: ts(size: 12, w: FontWeight.w600)),
          // Takes the free space, so the buttons stay at the right edge.
          Expanded(
            child: ListenableBuilder(
              listenable: Nav.I,
              builder: (_, _) => Text(
                '  ·  ${label ?? Nav.I.screenName}',
                style: ts(size: 12, c: tk.faint),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          if (label == null) const StatusPills(),
          if (isDesktop) const WindowButtons(),
        ],
      ),
    );
    if (!isDesktop) return bar;
    return GestureDetector(
      onDoubleTap: () async {
        if (await windowManager.isMaximized()) {
          windowManager.unmaximize();
        } else {
          windowManager.maximize();
        }
      },
      child: DragToMoveArea(child: bar),
    );
  }
}

class WindowButtons extends StatefulWidget {
  const WindowButtons({super.key});
  @override
  State<WindowButtons> createState() => _WindowButtonsState();
}

class _WindowButtonsState extends State<WindowButtons> with WindowListener {
  bool maxed = false;
  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    windowManager.isMaximized().then((v) => mounted ? setState(() => maxed = v) : null);
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowMaximize() => setState(() => maxed = true);
  @override
  void onWindowUnmaximize() => setState(() => maxed = false);

  Widget _b(IconData icon, VoidCallback onTap, {bool close = false, double size = 15}) => Hoverable(
    builder: (h) => GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 27,
        color: h ? (close ? const Color(0xFFE81123) : tk.raised2) : Colors.transparent,
        child: Icon(icon, size: size, color: h && close ? Colors.white : tk.sec),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Row(
    children: [
      _b(Icons.remove, () => windowManager.minimize()),
      // The square icons draw larger than the others at the same size.
      _b(maxed ? Icons.filter_none : Icons.crop_square, () => maxed ? windowManager.unmaximize() : windowManager.maximize(), size: 12),
      _b(Icons.close, () => windowManager.close(), close: true),
    ],
  );
}

class StatusPills extends StatelessWidget {
  const StatusPills({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Jobs.I,
      builder: (_, _) {
        final j = Jobs.I.current;
        if (j == null) return const SizedBox();
        final f = j.fraction;
        final count = Jobs.I.queue.length;
        return GestureDetector(
          onTap: () => Nav.I.toggle('log'),
          child: Container(
            height: 22,
            margin: const EdgeInsets.only(right: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: lk.tint(tk.raised, 0.2), borderRadius: BorderRadius.circular(11)),
            child: Row(
              children: [
                Icon(Icons.circle, size: 7, color: j.stalled ? tk.warn : lk.acc),
                const SizedBox(width: 6),
                Text(
                  '${j.name}${j.total != null ? ' ${j.done}/${j.total}' : ''}${f != null ? ' · ${(f * 100).floor()}%' : ''}'
                  '${count > 0 ? ' · $count more queued' : ''}',
                  style: ts(size: 11.5, w: FontWeight.w600, tab: true),
                ),
                const SizedBox(width: 8),
                SizedBox(width: 40, child: Progress(value: f, height: 4)),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ---------------- rail ----------------

class Rail extends StatelessWidget {
  const Rail({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Nav.I, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final nav = Nav.I;
    Widget item(IconData icon, String label, bool active, VoidCallback onTap, {int? badge}) => Hoverable(
      builder: (h) => GestureDetector(
        onTap: onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            width: 56,
            margin: const EdgeInsets.symmetric(vertical: 2),
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: active ? null : (h ? tk.raised.withValues(alpha: 0.5) : null),
              gradient: active ? softGrad() : null,
              borderRadius: BorderRadius.circular(lk.rControl + 2),
            ),
            child: Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (active) GradIcon(icon, size: 19) else Icon(icon, size: 19, color: tk.sec),
                    if (badge != null && badge > 0)
                      Positioned(
                        right: -10,
                        top: -6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(color: lk.acc, borderRadius: BorderRadius.circular(8)),
                          child: Text(
                            '$badge',
                            style: ts(size: 9.5, w: FontWeight.w700, c: lk.onAcc),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: ts(size: 11, c: active ? tk.text : tk.sec),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Container(
      width: 64,
      color: lk.starlight ? tk.rail.withValues(alpha: 0.6) : tk.rail,
      child: Column(
        children: [
          const SizedBox(height: 8),
          const SableLogo(size: 40),
          const SizedBox(height: 10),
          item(Icons.auto_stories_outlined, 'Library', nav.page == PageId.library, () {
            if (nav.page == PageId.library) {
              nav.closeDetail();
            } else {
              nav.go(PageId.library);
            }
          }),
          item(Icons.history, 'History', nav.page == PageId.history, () => nav.go(PageId.history)),
          item(Icons.insights_outlined, 'Stats', nav.page == PageId.stats, () => nav.go(PageId.stats)),
          item(Icons.settings_outlined, 'Settings', nav.page == PageId.settings, () => nav.go(PageId.settings)),
          const Spacer(),
          Container(height: 1, width: 40, color: tk.line, margin: const EdgeInsets.symmetric(vertical: 6)),
          item(Icons.keyboard_outlined, 'Keys', nav.keysOpen, () => nav.toggle('keys')),
          ListenableBuilder(
            listenable: AppLog.I,
            builder: (_, _) => item(Icons.receipt_long_outlined, 'Log', nav.logOpen, () => nav.toggle('log')),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

// ---------------- status bar ----------------

class StatusBar extends StatelessWidget {
  const StatusBar({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Jobs.I,
      builder: (_, _) {
        final j = Jobs.I.current;
        // A click anywhere on the bar (but its buttons) opens or closes the log.
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Nav.I.toggle('log'),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: lk.starlight ? tk.panel.withValues(alpha: 0.85) : tk.panel,
                border: Border(top: BorderSide(color: tk.line)),
              ),
              child: j == null ? _idle() : _running(j),
            ),
          ),
        );
      },
    );
  }

  Widget _idle() => Row(
    children: [
      Text('Ready', style: ts(w: FontWeight.w600)),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          Jobs.I.lastResult.isEmpty ? 'Nothing running' : Jobs.I.lastResult,
          style: ts(c: Jobs.I.lastFailed ? tk.danger : tk.sec),
          overflow: TextOverflow.ellipsis,
        ),
      ),
      const UpdateChip(),
      _libCount(),
      const SizedBox(width: 10),
      Btn.ghost('Log', icon: Icons.receipt_long_outlined, dense: true, onTap: () => Nav.I.toggle('log')),
    ],
  );

  Widget _libCount() => ListenableBuilder(
    listenable: Library.I,
    builder: (_, _) {
      final n = Library.I.volumes.length;
      return Text('$n books', style: ts(c: tk.faint, tab: true));
    },
  );

  Widget _running(Job j) {
    final f = j.fraction;
    final left = j.timeLeft;
    final queued = Jobs.I.queue.length;
    final stall = j.stalled;
    final stallFor = DateTime.now().difference(j.lastProgress).inSeconds;
    return Row(
      children: [
        Text(j.name, style: ts(w: FontWeight.w600)),
        const SizedBox(width: 8),
        Flexible(
          flex: 3,
          child: Text(
            '${j.detail}${j.total != null ? ' · ${j.done} of ${j.total}' : ''}${queued > 0 ? ' · $queued more queued' : ''}',
            style: ts(c: tk.sec, tab: true),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(width: 180, child: Progress(value: j.paused ? f : f)),
        const SizedBox(width: 8),
        SizedBox(
          width: 38,
          child: Text(f == null ? '' : '${(f * 100).floor()}%', style: ts(tab: true, w: FontWeight.w600)),
        ),
        Flexible(
          flex: 3,
          child: Text(
            j.paused
                ? 'Paused · ${formatDuration(j.elapsed)} elapsed'
                : stall
                ? 'No progress for $stallFor s · the log shows what is running · ${formatDuration(j.elapsed)} elapsed'
                : '${formatDuration(j.elapsed)} elapsed · ${f == null
                      ? 'size not known yet'
                      : left == null
                      ? 'working out time left…'
                      : humanLeft(left)}',
            style: ts(c: stall ? tk.warn : tk.sec, tab: true),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        if (j.canPause) Btn.ghost(j.paused ? 'Resume' : 'Pause', dense: true, onTap: Jobs.I.togglePause),
        Btn.ghost('Stop', dense: true, icon: Icons.stop_circle_outlined, onTap: Jobs.I.stop),
        Btn.ghost('Log', dense: true, icon: Icons.receipt_long_outlined, onTap: () => Nav.I.toggle('log')),
      ],
    );
  }
}

// ---------------- log drawer ----------------

class LogDrawer extends StatelessWidget {
  const LogDrawer({super.key});
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 220,
      decoration: BoxDecoration(
        color: tk.panel,
        border: Border(top: BorderSide(color: tk.line2)),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 12)],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 4),
            child: Row(
              children: [
                Text('Log', style: ts(w: FontWeight.w600)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    AppLog.I.logDir ?? '',
                    style: ts(c: tk.faint, size: 11.5, mono: true),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Btn.ghost(
                  'Copy',
                  dense: true,
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: AppLog.I.lines.join('\n')));
                    toast('Log copied');
                  },
                ),
                Btn.ghost('Clear', dense: true, onTap: AppLog.I.clear),
                Btn.ghost('Close', dense: true, onTap: () => Nav.I.toggle('log')),
              ],
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: AppLog.I,
              builder: (_, _) {
                final lines = AppLog.I.lines;
                return Container(
                  color: tk.field,
                  child: ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    itemCount: lines.length,
                    itemBuilder: (_, i) {
                      final l = lines[lines.length - 1 - i];
                      return Text(
                        l,
                        style: ts(
                          mono: true,
                          size: 11.5,
                          c: l.contains('ERROR')
                              ? tk.danger
                              : l.contains('WARN')
                              ? tk.warn
                              : tk.sec,
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------- keyboard shortcuts popup ----------------

const keyGroups = <(String, List<(String, String)>)>[
  (
    'Anywhere',
    [
      ('K', 'Keyboard shortcuts'),
      ('/', 'Search the library'),
      ('Ctrl+F', 'Search the library'),
      ('Ctrl+W', 'Close Sable'),
      ('F, F11', 'Full screen'),
      ('H', 'Hide panels'),
      ('M', 'Show or hide the sidebar (in the reader: the controls menu)'),
      ('L', 'Open or close the log'),
      ('S', 'Settings'),
      ('Esc', 'Close, innermost first'),
    ],
  ),
  (
    'Library',
    [
      ('Click', 'Open a book or series'),
      ('Double-click', 'Read or continue'),
      ('Ctrl+click', 'Tick'),
      ('Shift+click', 'Tick a range'),
      ('Ctrl+A', 'Tick everything shown'),
      ('R', 'Random book'),
      ('+ −, Ctrl+wheel', 'Bigger or smaller covers'),
      ('Backspace', 'Back to the library'),
      ('Mouse ◀ ▶', 'Back / forward through where you\'ve been'),
    ],
  ),
  (
    'Reader',
    [
      ('← →', 'Previous / next page'),
      ('PgUp PgDn', 'Previous / next page'),
      ('Click the page', 'Show or hide the controls'),
      ('Space, H, Enter', 'Show the controls until pressed again (or Esc)'),
      ('M', 'Controls menu: arrows move, Space/Enter choose, M/Esc close'),
      ('S', 'Reader settings'),
      ('A', 'Text & spacing'),
      ('C', 'Crop page borders (PDF)'),
      ('Home End', 'Start / end of the chapter'),
      ('+ −', 'Text size'),
      ('D', 'One or two pages'),
      ('T', 'Contents'),
      ('B', 'Bookmark this page'),
      ('/', 'Search in the book'),
      ('V', 'Favourite'),
      ('N', 'Next volume'),
      ('Mouse ◀ ▶', 'Previous / next page (can be changed)'),
      ('Esc', 'Close the reader'),
    ],
  ),
  (
    'Pictures',
    [
      ('Click a picture', 'Open it full screen'),
      ('← →', 'Previous / next picture in the book'),
      ('Wheel, drag', 'Zoom, move'),
      ('Esc, click outside', 'Close'),
    ],
  ),
  ('Dialogs', [('Enter', 'Confirm'), ('Esc', 'Cancel')]),
];

class KeysPopup extends StatelessWidget {
  const KeysPopup({super.key});
  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      // Its own Material, so text isn't drawn with the "no theme" yellow underline.
      child: Material(
        type: MaterialType.transparency,
        child: GestureDetector(
          onTap: () => Nav.I.toggle('keys'),
          child: Container(
            color: Colors.black54,
            alignment: Alignment.center,
            child: GestureDetector(
              onTap: () {},
              child: LayoutBuilder(
                builder: (context, c) {
                  final maxW = c.maxWidth - 48;
                  final maxH = c.maxHeight - 48;
                  final cols = (maxW / 340).floor().clamp(1, 4);
                  return ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: cols * 340.0 + 42, maxHeight: maxH),
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: tk.panel,
                        borderRadius: BorderRadius.circular(lk.rPanel),
                        border: Border.all(color: tk.line2),
                        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 24)],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Keyboard shortcuts',
                                style: ts(size: lk.fontSize + 2, w: FontWeight.w700),
                              ),
                              const SizedBox(width: 10),
                              Text('K or Esc closes', style: ts(size: 12, c: tk.faint)),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Flexible(
                            child: SingleChildScrollView(
                              child: Wrap(
                                spacing: 0,
                                runSpacing: 16,
                                children: [
                                  for (final g in keyGroups)
                                    Container(
                                      width: 340,
                                      // A line down the left of each section.
                                      padding: const EdgeInsets.only(left: 14, right: 6),
                                      decoration: BoxDecoration(
                                        border: Border(left: BorderSide(color: tk.line2)),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            g.$1,
                                            style: ts(size: 12.5, c: tk.text, w: FontWeight.w700),
                                          ),
                                          Container(height: 1, margin: const EdgeInsets.only(top: 6, bottom: 8), color: tk.line2),
                                          for (final k in g.$2)
                                            Padding(
                                              padding: const EdgeInsets.symmetric(vertical: 2),
                                              child: Row(
                                                children: [
                                                  SizedBox(
                                                    width: 120,
                                                    child: Align(
                                                      alignment: Alignment.centerLeft,
                                                      child: Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                                        decoration: BoxDecoration(
                                                          color: tk.raised,
                                                          borderRadius: BorderRadius.circular(4),
                                                          border: Border.all(color: tk.line2),
                                                        ),
                                                        child: Text(k.$1, style: ts(mono: true, size: 11.5)),
                                                      ),
                                                    ),
                                                  ),
                                                  Expanded(
                                                    child: Text(k.$2, style: ts(c: tk.sec)),
                                                  ),
                                                ],
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
