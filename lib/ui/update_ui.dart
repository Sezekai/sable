// Sable's update screens (app-standards/updates, kit 1.2), built from Docket's
// example with Sable's own widgets: ask with the size and what's new →
// download with the full progress display and Stop → "Restart now" /
// "When I quit" (PC) or "Install" (phone) → "Updated to …" after the restart.
//
// The updating itself is lib/core/app_updater.dart, which is the kit's file,
// unchanged.

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import '../core/app_updater.dart';
import '../core/jobs.dart';
import '../core/platform.dart';
import 'app.dart' show navKey;
import 'widgets.dart';

/// Closes Sable properly (set by main.dart): the same as closing the window,
/// so the open book's session, the library and settings are saved first.
VoidCallback? quitSable;

/// "When I quit Sable": the downloaded update goes in when Sable closes.
bool installOnQuit = false;

AppUpdater get _u => AppUpdater.I;

/// The update is waiting in the job queue behind other work.
final ValueNotifier<bool> updateQueued = ValueNotifier(false);

/// The start-up message was closed with ×.
final ValueNotifier<bool> bannerClosed = ValueNotifier(false);

void openReleasePage() => launchUrl(
  Uri.parse(_u.latest?.page.isNotEmpty == true ? _u.latest!.page : 'https://github.com/${_u.cfg.repo}/releases/latest'),
  mode: LaunchMode.externalApplication,
);

/// Checks for a newer Sable a few seconds after start-up (the banner says so),
/// then twice a day while Sable runs.
void checkForUpdateSoon() {
  Timer(const Duration(seconds: 4), _u.check);
  Timer.periodic(const Duration(hours: 12), (_) {
    if (!_u.busy && !_u.ready) _u.check();
  });
}

String _mb(int b) => '${(b / 1048576).toStringAsFixed(1)} MB';

String _detail() {
  final s = _u.speed;
  return '${_mb(_u.received)} of ${_u.total > 0 ? _mb(_u.total) : '?'}${s > 0 ? ' · ${(s / 1048576).toStringAsFixed(1)} MB/s' : ''}';
}

bool get _downloading => _u.phase == UpdatePhase.downloading || _u.phase == UpdatePhase.checking;

/// The Update button: asks, downloads with progress, then installs.
Future<void> startUpdate() async {
  final ctx = navKey.currentContext;
  final r = _u.latest;
  if (ctx == null || r == null) return;
  if (_u.ready) return finishUpdate();
  if (_u.busy || updateQueued.value) return;
  final why = _u.cantUpdate;
  if (why != null) {
    if (await confirm(ctx, 'Update Sable by hand', why, confirmLabel: 'Open the download page')) openReleasePage();
    return;
  }
  if (!ctx.mounted) return;
  final notes = r.notes.split('\n').where((l) => l.trim().isNotEmpty).take(10).join('\n');
  final ok = await showDialog<bool>(
    context: ctx,
    barrierColor: Colors.black54,
    builder: (c) => AppDialog(
      title: 'Update to Sable ${r.version}?',
      width: 540,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isPhone
                ? 'It downloads from GitHub (${r.size > 0 ? _mb(r.size) : 'size not known'}), then Android\'s installer opens: press Install. '
                      'Your library, reading records, downloaded books and settings stay as they are.'
                : 'It downloads from GitHub (${r.size > 0 ? _mb(r.size) : 'size not known'}) and is checked. Then Sable closes, the new version goes in '
                      'place of this one, and Sable opens again. Your library, history, settings and covers aren\'t touched, and if anything '
                      'goes wrong the old version is put back.',
            style: ts(c: tk.sec),
          ),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('What\'s new', style: ts(w: FontWeight.w600)),
            const SizedBox(height: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: SingleChildScrollView(
                child: Text(notes, style: ts(size: 12, c: tk.sec)),
              ),
            ),
          ],
        ],
      ),
      actions: [
        Btn('Cancel', onTap: () => Navigator.pop(c, false)),
        Btn.primary('Download${r.size > 0 ? ' ${_mb(r.size)}' : ''}', icon: Icons.download, onTap: () => Navigator.pop(c, true)),
      ],
      onEnter: () => Navigator.pop(c, true),
    ),
  );
  if (ok != true) return;
  // A job in Sable's queue, so the status bar (PC) and the progress line
  // (phone) show it too, with Stop.
  final c = Completer<bool>();
  updateQueued.value = true;
  Jobs.I.add(
    Job('Downloading Sable ${r.version}', (job) async {
      updateQueued.value = false;
      if (job.cancelled) {
        c.complete(false);
        return null;
      }
      final watch = Timer.periodic(const Duration(milliseconds: 300), (_) {
        if (job.cancelled) _u.cancel();
        if (_u.phase == UpdatePhase.checking) job.setDetail(_u.step);
      });
      try {
        final ok = await _u.download(
          onProgress: (d, t) => job.progress(d, total: t > 0 ? t : null, detail: _detail()),
        );
        c.complete(ok);
        if (!ok && _u.error != null) throw Exception(_u.error);
        return ok ? 'Sable ${r.version} downloaded and checked' : null;
      } finally {
        watch.cancel();
        if (!c.isCompleted) c.complete(false);
      }
    }),
  );
  // Stopped while it was still waiting in the queue.
  void dropped() {
    if (updateQueued.value &&
        Jobs.I.current?.name != 'Downloading Sable ${r.version}' &&
        !Jobs.I.isQueued('Downloading Sable ${r.version}')) {
      updateQueued.value = false;
      if (!c.isCompleted) c.complete(false);
    }
  }

  Jobs.I.addListener(dropped);
  final done = await c.future;
  Jobs.I.removeListener(dropped);
  if (done) await finishUpdate();
}

/// Downloaded: restart now (PC) or open the installer (phone).
Future<void> finishUpdate() async {
  final ctx = navKey.currentContext;
  if (ctx == null || !_u.ready) return;
  final v = _u.latest!.version;
  if (isPhone) {
    // Android's installer opens; if it can't, say why (the APK stays, ready to try again).
    if (!await _u.install()) await _installFailed();
    return;
  }
  final now = await showDialog<bool>(
    context: ctx,
    barrierColor: Colors.black54,
    builder: (c) => AppDialog(
      title: 'Restart to finish?',
      body: Text(
        'Sable $v is downloaded and checked. Sable closes for a few seconds while it\'s put in place, then opens again. '
        'A book you have open is saved where you are.',
        style: ts(c: tk.sec),
      ),
      actions: [
        Btn('When I quit Sable', onTap: () => Navigator.pop(c, false)),
        Btn.primary('Restart now', icon: Icons.restart_alt, onTap: () => Navigator.pop(c, true)),
      ],
      onEnter: () => Navigator.pop(c, true),
    ),
  );
  if (now == true) {
    // Quit only once the install has started (UPDATES.md "Quit only if the install
    // started"): closing then stops running jobs and saves everything. If it didn't
    // start, Sable and its jobs keep running and the update stays ready.
    if (await _u.install(restart: true)) {
      quitSable?.call();
    } else {
      await _installFailed();
    }
  } else if (now == false) {
    installOnQuit = true;
    toast('Sable $v goes in when you close Sable.', ToastKind.info);
  }
}

/// Bumped when the update is made ready again after a failed install, so the
/// update screens show "Restart to update" / "Install" again.
final ValueNotifier<int> updateRetry = ValueNotifier(0);

/// An install that didn't start: shows why, and leaves the downloaded update
/// ready to try again. (The kit marks it failed; nothing was changed, and the
/// checked files are still there, so it's put back to ready.)
Future<void> _installFailed() async {
  final why = _u.error ?? 'The update couldn\'t be started.';
  final staged = isPhone || Directory(p.join(_u.workFolder, 'App')).existsSync();
  if (staged && _u.phase != UpdatePhase.ready) {
    _u.phase = UpdatePhase.ready;
    updateRetry.value++;
  }
  final ctx = navKey.currentContext;
  if (ctx == null || !ctx.mounted) {
    toast(why, ToastKind.error);
    return;
  }
  final open = await confirm(
    ctx,
    isPhone ? 'The installer didn\'t open' : 'The update didn\'t start',
    '$why\n\n${staged ? (isPhone ? 'The update is still downloaded: press Install to try again.' : 'Sable is still running, and the update is still downloaded: press Restart to update to try again.') : 'Press Update to download it again.'}',
    confirmLabel: 'Open the download page',
  );
  if (open) openReleasePage();
}

/// The bar, percentage, MB done of MB total, speed, time elapsed and time left.
class _UpdateProgress extends StatelessWidget {
  const _UpdateProgress();
  @override
  Widget build(BuildContext context) {
    final u = _u;
    final f = u.phase == UpdatePhase.checking ? null : u.fraction;
    final left = u.timeLeft;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: Progress(value: f, height: 8)),
            const SizedBox(width: 10),
            SizedBox(
              width: 40,
              child: Text(
                f == null ? '' : '${(f * 100).floor()}%',
                textAlign: TextAlign.right,
                style: ts(tab: true, w: FontWeight.w600),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(u.phase == UpdatePhase.checking ? u.step : _detail(), style: ts(size: 12, c: tk.sec, tab: true)),
        Text(
          '${formatDuration(u.elapsed)} elapsed · ${u.phase == UpdatePhase.checking
              ? 'almost done'
              : left == null
              ? 'working out time left…'
              : humanLeft(left)}',
          style: ts(size: 12, c: tk.faint, tab: true),
        ),
      ],
    );
  }
}

/// Settings → About: the version, update progress and buttons (PC and phone).
class UpdateBox extends StatelessWidget {
  const UpdateBox({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_u, updateQueued, updateRetry]),
    builder: (_, _) {
      final u = _u;
      final r = u.latest;
      final downloading = _downloading;
      final status = downloading
          ? 'Downloading Sable ${r?.version ?? ''}…'
          : updateQueued.value
          ? 'Sable ${r?.version ?? ''} downloads once "${Jobs.I.current?.name ?? 'the current job'}" is done (or stop that job in the status bar).'
          : u.checking
          ? 'Checking for updates…'
          : u.ready
          ? 'Sable ${r!.version} is downloaded and ready to install.'
          : u.available
          ? 'Sable ${r!.version} is out.'
          : u.checkError != null
          ? 'Couldn\'t check for updates: ${u.checkError}'
          : u.checkedAt != null
          ? 'This is the newest version.'
          : '';
      return SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Sable ${u.cfg.current}', style: ts(w: FontWeight.w700, size: 14)),
            if (status.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(status, style: ts(size: 12, c: u.available ? lk.acc : (u.checkError != null ? tk.warn : tk.faint))),
            ],
            if (downloading) ...[const SizedBox(height: 10), const _UpdateProgress()],
            if (u.error != null && !downloading) ...[
              const SizedBox(height: 6),
              Text(u.error!, style: ts(size: 12, c: u.phase == UpdatePhase.failed ? tk.danger : tk.warn)),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (downloading || updateQueued.value)
                  Btn(
                    'Stop',
                    icon: Icons.stop_circle_outlined,
                    onTap: () {
                      u.cancel();
                      if (downloading) Jobs.I.stop();
                      updateQueued.value = false;
                    },
                  )
                else if (u.ready)
                  Btn.primary(
                    isPhone ? 'Install ${r!.version}' : 'Restart to update',
                    icon: isPhone ? Icons.install_mobile : Icons.restart_alt,
                    onTap: finishUpdate,
                  )
                else if (u.available)
                  Btn.primary('Update to ${r!.version}', icon: Icons.system_update_alt, onTap: startUpdate),
                if (!downloading) Btn('Check for updates', icon: Icons.refresh, onTap: u.checking ? null : u.check),
                if (u.available || u.error != null) Btn.ghost('Download page', icon: Icons.open_in_new, onTap: openReleasePage),
              ],
            ),
            if (u.available && !u.ready && !downloading)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  isPhone
                      ? 'Downloads here, then Android\'s installer opens.'
                      : 'Downloads here, then Sable restarts into the new version. Nothing to unzip.',
                  style: ts(size: 12, c: tk.faint),
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// In the PC's status bar: shows when there's a newer Sable.
class UpdateChip extends StatelessWidget {
  const UpdateChip({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_u, updateRetry]),
    builder: (_, _) {
      if (!_u.available || _u.busy) return const SizedBox.shrink();
      final v = _u.latest!.version;
      return Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Tooltip(
          message: _u.ready ? 'Restart into Sable $v' : 'Download and install Sable $v',
          child: GestureDetector(
            onTap: startUpdate,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_u.ready ? Icons.restart_alt : Icons.system_update_alt, size: 15, color: lk.acc),
                  const SizedBox(width: 6),
                  Text(
                    _u.ready ? 'Restart to update' : 'Update to $v',
                    style: ts(c: lk.acc, w: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// The message at start-up when there's a newer Sable (PC and phone). While
/// the update downloads it shows the progress, with Stop. × hides it until
/// the next start.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_u, bannerClosed, updateQueued, updateRetry]),
    builder: (context, _) {
      final u = _u;
      final downloading = _downloading;
      if (!downloading && (!u.available || bannerClosed.value)) return const SizedBox.shrink();
      final v = u.latest!.version;
      return Container(
        margin: EdgeInsets.fromLTRB(isPhone ? 8 : 12, 0, isPhone ? 8 : 12, 6),
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
        decoration: BoxDecoration(
          color: tk.raised,
          borderRadius: BorderRadius.circular(lk.rPanel),
          border: Border.all(color: lk.acc.withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            GradIcon(Icons.system_update_alt, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: downloading
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Downloading Sable $v', style: ts(w: FontWeight.w600)),
                        const SizedBox(height: 6),
                        const _UpdateProgress(),
                      ],
                    )
                  : Text(
                      u.ready
                          ? 'Sable $v is downloaded and ready to install.'
                          : updateQueued.value
                          ? 'Sable $v downloads once the current job is done.'
                          : 'Sable $v is out (you have ${u.cfg.current}).',
                      style: ts(w: FontWeight.w600),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
            const SizedBox(width: 8),
            if (downloading)
              Btn.ghost(
                'Stop',
                icon: Icons.stop_circle_outlined,
                dense: true,
                onTap: () {
                  u.cancel();
                  Jobs.I.stop();
                },
              )
            else if (!updateQueued.value)
              Btn.primary(
                u.ready ? (isPhone ? 'Install' : 'Restart to update') : 'Update',
                icon: u.ready ? Icons.restart_alt : Icons.system_update_alt,
                dense: true,
                onTap: startUpdate,
              ),
            if (!downloading) ...[
              const SizedBox(width: 4),
              IconBtn(Icons.close, tooltip: 'Not now', onTap: () => bannerClosed.value = true),
            ],
          ],
        ),
      );
    },
  );
}

/// After start-up: says what an update did, once.
void reportUpdateOnStart({required String lastVersion, required ({bool ok, String message})? result}) {
  final now = _u.cfg.current;
  if (result != null && !result.ok) {
    toast('The update didn\'t finish: ${result.message}', ToastKind.error);
    return;
  }
  if (lastVersion.isNotEmpty && lastVersion != now && now != 'dev' && AppUpdater.newer(now, lastVersion)) {
    toast('Updated to Sable $now');
  }
}
