import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/platform.dart';
import '../core/updates.dart';

import 'look.dart';

Tokens get tk => Look.I.t;
Look get lk => Look.I;

TextStyle ts({double? size, FontWeight? w, Color? c, bool mono = false, bool tab = false}) => TextStyle(
  fontSize: size ?? lk.fontSize,
  fontWeight: w,
  color: c ?? tk.text,
  fontFamily: mono ? 'JetBrains Mono' : (lk.font == 'Inter' ? 'Inter' : lk.font),
  fontFeatures: tab ? const [FontFeature.tabularFigures()] : null,
  height: 1.25,
);

enum BtnKind { primary, normal, ghost, dangerGhost, danger }

class Btn extends StatefulWidget {
  const Btn(this.label, {super.key, this.onTap, this.icon, this.kind = BtnKind.normal, this.tooltip, this.dense = false, this.big = false});
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final BtnKind kind;
  final String? tooltip;
  final bool dense;

  /// A tall button that fills the width (the main Read button).
  final bool big;

  const Btn.primary(this.label, {super.key, this.onTap, this.icon, this.tooltip, this.dense = false, this.big = false})
    : kind = BtnKind.primary;
  const Btn.ghost(this.label, {super.key, this.onTap, this.icon, this.tooltip, this.dense = false}) : kind = BtnKind.ghost, big = false;

  @override
  State<Btn> createState() => _BtnState();
}

class _BtnState extends State<Btn> {
  bool hover = false;
  bool focus = false;

  @override
  Widget build(BuildContext context) {
    final k = widget.kind;
    final enabled = widget.onTap != null;
    Color fg;
    Color? bg;
    Gradient? grad;
    Border? border;
    switch (k) {
      case BtnKind.primary:
        grad = lk.grad;
        fg = lk.onAcc;
      case BtnKind.normal:
        // Hovered: lighter, with an accent edge, so it's clear it can be pressed.
        bg = hover ? Color.lerp(tk.raised2, Colors.white, 0.04) : tk.raised;
        fg = tk.text;
        border = Border.all(color: hover && enabled ? lk.acc.withValues(alpha: 0.65) : tk.line2);
      case BtnKind.ghost:
        bg = hover ? tk.raised : null;
        fg = tk.sec;
      case BtnKind.dangerGhost:
        bg = hover ? tk.danger.withValues(alpha: 0.1) : null;
        fg = tk.danger;
        border = Border.all(color: tk.danger.withValues(alpha: 0.4));
      case BtnKind.danger:
        bg = tk.danger;
        fg = Colors.white;
    }
    final child = Container(
      height: widget.big ? 52 : (widget.dense ? lk.hControl - 4 : lk.hControl),
      padding: EdgeInsets.symmetric(horizontal: widget.label.isEmpty ? 6 : 10),
      decoration: BoxDecoration(
        color: bg,
        gradient: grad,
        border: focus ? Border.all(color: lk.outline, width: lk.outlineWidth) : border,
        borderRadius: BorderRadius.circular(lk.rControl),
        boxShadow: lk.buttons == 'glow' && k == BtnKind.primary
            ? [BoxShadow(color: lk.acc.withValues(alpha: 0.45), blurRadius: 12, offset: const Offset(0, 4))]
            : null,
      ),
      child: Row(
        mainAxisSize: widget.big ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.icon != null) Icon(widget.icon, size: widget.big ? 24 : 16, color: fg),
          if (widget.icon != null && widget.label.isNotEmpty) SizedBox(width: widget.big ? 10 : 6),
          if (widget.label.isNotEmpty && widget.big)
            Flexible(
              child: Text(
                widget.label,
                style: ts(w: FontWeight.w600, c: fg, size: 16),
                overflow: TextOverflow.ellipsis,
              ),
            )
          else if (widget.label.isNotEmpty)
            Text(
              widget.label,
              style: ts(w: FontWeight.w600, c: fg),
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
    );
    Widget w = Opacity(
      opacity: enabled ? 1 : 0.45,
      child: FocusableActionDetector(
        enabled: enabled,
        onShowFocusHighlight: (v) => setState(() => focus = v),
        onShowHoverHighlight: (v) => setState(() => hover = v),
        mouseCursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap?.call())},
        child: GestureDetector(onTap: widget.onTap, child: child),
      ),
    );
    if (widget.tooltip != null) w = Tooltip(message: widget.tooltip!, child: w);
    return w;
  }
}

class IconBtn extends StatelessWidget {
  const IconBtn(this.icon, {super.key, this.onTap, this.tooltip, this.active = false, this.color, this.size = 16, this.box});
  final IconData icon;
  final double? box;
  final VoidCallback? onTap;
  final String? tooltip;
  final bool active;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) {
    return _Hover(
      builder: (h) => Tooltip(
        message: tooltip ?? '',
        child: GestureDetector(
          onTap: onTap,
          child: MouseRegion(
            cursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
            child: Container(
              width: box ?? lk.hControl,
              height: box ?? lk.hControl,
              decoration: BoxDecoration(
                color: active ? lk.tint(tk.raised, 0.2) : (h ? tk.raised2 : null),
                borderRadius: BorderRadius.circular(lk.rControl),
              ),
              child: Icon(icon, size: size, color: color ?? (active ? lk.acc : tk.sec)),
            ),
          ),
        ),
      ),
    );
  }
}

class _Hover extends StatefulWidget {
  const _Hover({required this.builder});
  final Widget Function(bool hover) builder;
  @override
  State<_Hover> createState() => _HoverState();
}

class _HoverState extends State<_Hover> {
  bool h = false;
  // While the wheel is scrolling, things passing under a still pointer don't
  // light up one after another (as in a web browser); moving the mouse does.
  void _on() {
    if (!h && !SmoothScroll.wheeling) setState(() => h = true);
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => _on(),
    onHover: (_) => _on(),
    onExit: (_) {
      if (h) setState(() => h = false);
    },
    child: widget.builder(h),
  );
}

class Hoverable extends StatelessWidget {
  const Hoverable({super.key, required this.builder});
  final Widget Function(bool hover) builder;
  @override
  Widget build(BuildContext context) => _Hover(builder: builder);
}

/// Segmented control: a field-coloured track; the chosen segment is raised2.
class Seg<T> extends StatelessWidget {
  const Seg({super.key, required this.value, required this.items, required this.onChanged});
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;

  TextStyle _style(bool on) => ts(w: FontWeight.w600, c: on ? lk.onAcc : tk.sec, size: lk.fontSize - 1);

  @override
  Widget build(BuildContext context) {
    // When there isn't room for every label at full size (a phone, a narrow
    // panel), the segments share the width and their labels shrink to fit.
    return LayoutBuilder(
      builder: (context, box) {
        var natural = 6.0;
        for (final it in items) {
          final tp = TextPainter(
            text: TextSpan(text: it.$2, style: _style(false)),
            textDirection: TextDirection.ltr,
            maxLines: 1,
          )..layout();
          natural += tp.width + 20;
        }
        final squeeze = box.hasBoundedWidth && natural > box.maxWidth;
        final spread = squeeze || (box.hasBoundedWidth && box.minWidth >= box.maxWidth);
        Widget item((T, String) it) {
          final on = it.$1 == value;
          final label = Text(it.$2, maxLines: 1, style: _style(on));
          return GestureDetector(
            onTap: () => onChanged(it.$1),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: spread ? 4 : 10),
                alignment: Alignment.center,
                // The chosen one carries the accent gradient (the logo's colours).
                decoration: BoxDecoration(gradient: on ? lk.grad : null, borderRadius: BorderRadius.circular(lk.rControl - 1)),
                child: spread ? FittedBox(fit: BoxFit.scaleDown, child: label) : label,
              ),
            ),
          );
        }

        return Container(
          height: lk.hControl,
          width: spread ? box.maxWidth : null,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: tk.field,
            borderRadius: BorderRadius.circular(lk.rControl),
            border: Border.all(color: tk.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [for (final it in items) spread ? Expanded(child: item(it)) : item(it)],
          ),
        );
      },
    );
  }
}

/// A drop-down styled like the other controls.
class Drop<T> extends StatelessWidget {
  const Drop({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.width,
    this.icon,
    this.tooltip,
    this.prefix,
  });
  final String? prefix;

  /// Shown before the choice, to say what it's for (such as sorting).
  final IconData? icon;
  final String? tooltip;
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;
  final double? width;
  @override
  Widget build(BuildContext context) {
    final label = items.where((e) => e.$1 == value).map((e) => e.$2).firstOrNull ?? '';
    return PopupMenuButton<T>(
      tooltip: tooltip ?? '',
      onSelected: onChanged,
      itemBuilder: (_) => [
        for (final it in items)
          PopupMenuItem<T>(
            value: it.$1,
            height: lk.hControl + 4,
            child: Text(it.$2, style: ts(c: it.$1 == value ? lk.acc : tk.text)),
          ),
      ],
      child: Container(
        height: lk.hControl,
        width: width,
        padding: const EdgeInsets.only(left: 10, right: 6),
        decoration: BoxDecoration(
          color: tk.raised,
          borderRadius: BorderRadius.circular(lk.rControl),
          border: Border.all(color: tk.line),
        ),
        child: Row(
          mainAxisSize: width == null ? MainAxisSize.min : MainAxisSize.max,
          children: [
            if (icon != null) ...[Icon(icon, size: 15, color: tk.sec), const SizedBox(width: 6)],
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: [
                    if (prefix != null)
                      TextSpan(
                        text: prefix,
                        style: ts(c: tk.sec),
                      ),
                    TextSpan(text: label),
                  ],
                ),
                style: ts(),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.expand_more, size: 14, color: tk.sec),
          ],
        ),
      ),
    );
  }
}

/// When something was last typed into a text box: single-key shortcuts wait a
/// moment after typing, so a letter typed just as the box lost focus doesn't
/// hide the side menu or the panels.
DateTime lastTyped = DateTime(0);

class Field extends StatelessWidget {
  const Field({
    super.key,
    this.controller,
    this.hint,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.width,
    this.icon,
    this.autofocus = false,
    this.mono = false,
    this.onClear,
  });

  /// Shows an × while there's text; it empties the box and calls this.
  final VoidCallback? onClear;
  final TextEditingController? controller;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final double? width;
  final IconData? icon;
  final bool autofocus;
  final bool mono;
  @override
  Widget build(BuildContext context) {
    // A little taller than buttons, so text (and its descenders) has room.
    final h = lk.hControl + 6;
    return SizedBox(
      height: h,
      width: width,
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        autofocus: autofocus,
        onChanged: (v) {
          lastTyped = DateTime.now();
          onChanged?.call(v);
        },
        onSubmitted: onSubmitted,
        style: ts(mono: mono),
        textAlignVertical: TextAlignVertical.center,
        cursorColor: lk.acc,
        decoration: InputDecoration(
          isDense: true,
          // The box fills the whole control height, so it lines up with the buttons beside it.
          constraints: BoxConstraints.tightFor(height: h),
          hintText: hint,
          hintStyle: ts(c: tk.faint),
          prefixIcon: icon == null ? null : Icon(icon, size: 16, color: tk.faint),
          prefixIconConstraints: BoxConstraints(minWidth: 32, minHeight: lk.hControl + 6),
          suffixIcon: onClear == null || controller == null
              ? null
              : ListenableBuilder(
                  listenable: controller!,
                  builder: (_, _) => controller!.text.isEmpty
                      ? const SizedBox.shrink()
                      : MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            onTap: () {
                              controller!.clear();
                              onClear!();
                            },
                            child: Tooltip(
                              message: 'Clear',
                              child: Icon(Icons.close, size: 16, color: tk.sec),
                            ),
                          ),
                        ),
                ),
          suffixIconConstraints: BoxConstraints(minWidth: 32, minHeight: lk.hControl + 6),
          filled: true,
          fillColor: tk.field,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(lk.rControl),
            borderSide: BorderSide(color: tk.line),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(lk.rControl),
            borderSide: BorderSide(color: lk.outline, width: lk.outlineWidth),
          ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(lk.rControl)),
        ),
      ),
    );
  }
}

/// An icon painted with the accent gradient (the logo's colours).
class GradIcon extends StatelessWidget {
  const GradIcon(this.icon, {super.key, this.size = 20});
  final IconData icon;
  final double size;
  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.srcIn,
    shaderCallback: (r) => lk.grad.createShader(r),
    child: Icon(icon, size: size, color: Colors.white),
  );
}

/// A faint wash of the accent gradient, behind something chosen (a tab, a rail item).
Gradient softGrad([double a = 0.22]) => LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [for (final c in Look.I.accent) c.withValues(alpha: a)],
);

/// A number with − and + either side (no slider). Holding a button repeats it;
/// tapping the number lets you type an exact value.
class NumStep extends StatefulWidget {
  const NumStep({
    super.key,
    required this.value,
    required this.step,
    required this.min,
    required this.max,
    required this.onChanged,
    this.format,
    this.title = 'Value',
  });
  final double value, step, min, max;
  final ValueChanged<double> onChanged;
  final String Function(double v)? format;
  final String title;
  @override
  State<NumStep> createState() => _NumStepState();
}

class _NumStepState extends State<NumStep> {
  Timer? _repeat;
  late double _v = widget.value;

  @override
  void didUpdateWidget(NumStep old) {
    super.didUpdateWidget(old);
    if (_repeat == null) _v = widget.value;
  }

  String _fmt(double v) {
    if (widget.format != null) return widget.format!(v);
    return v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(v * 2 == (v * 2).roundToDouble() ? 1 : 2);
  }

  double _snap(double v) {
    final n = (v / widget.step).round() * widget.step;
    return double.parse(n.clamp(widget.min, widget.max).toStringAsFixed(4));
  }

  void _bump(int dir) {
    final n = _snap(_v + dir * widget.step);
    if (n == _v) return;
    setState(() => _v = n);
    widget.onChanged(n);
  }

  void _hold(int dir) {
    _repeat?.cancel();
    var ticks = 0;
    _repeat = Timer.periodic(const Duration(milliseconds: 90), (_) {
      if (++ticks > 3) _bump(dir);
    });
  }

  void _release() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  void dispose() {
    _repeat?.cancel();
    super.dispose();
  }

  Widget _btn(IconData icon, int dir) => Listener(
    onPointerDown: (_) => _hold(dir),
    onPointerUp: (_) => _release(),
    onPointerCancel: (_) => _release(),
    child: IconBtn(icon, size: 17, onTap: () => _bump(dir)),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      height: lk.hControl,
      decoration: BoxDecoration(
        color: tk.field,
        border: Border.all(color: tk.line),
        borderRadius: BorderRadius.circular(lk.rControl),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _btn(Icons.remove, -1),
          GestureDetector(
            onTap: () async {
              final t = await ask(context, widget.title, initial: _fmt(_v).replaceAll(RegExp(r'[^0-9.\-]'), ''), confirmLabel: 'Set');
              final n = double.tryParse((t ?? '').replaceAll(RegExp(r'[^0-9.\-]'), ''));
              if (n == null) return;
              final v = _snap(n);
              setState(() => _v = v);
              widget.onChanged(v);
            },
            child: MouseRegion(
              cursor: SystemMouseCursors.text,
              child: Container(
                constraints: const BoxConstraints(minWidth: 46),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(_fmt(_v), style: ts(w: FontWeight.w600, tab: true)),
              ),
            ),
          ),
          _btn(Icons.add, 1),
        ],
      ),
    );
  }
}

/// A box for typing an exact percentage (like 103), with a % after it.
/// Enter or leaving the box applies it; the value is kept within [min]–[max].
class PercentField extends StatefulWidget {
  const PercentField({super.key, required this.value, required this.min, required this.max, required this.onSet});
  final double value; // 1.0 = 100%
  final double min, max;
  final ValueChanged<double> onSet;
  @override
  State<PercentField> createState() => _PercentFieldState();
}

class _PercentFieldState extends State<PercentField> {
  late final TextEditingController ctl = TextEditingController(text: _text(widget.value));
  final FocusNode focus = FocusNode();

  static String _text(double v) => '${(v * 100).round()}';

  @override
  void initState() {
    super.initState();
    focus.addListener(() {
      if (!focus.hasFocus) _apply();
    });
  }

  @override
  void didUpdateWidget(PercentField old) {
    super.didUpdateWidget(old);
    if (!focus.hasFocus && ctl.text != _text(widget.value)) ctl.text = _text(widget.value);
  }

  void _apply() {
    final n = double.tryParse(ctl.text.replaceAll('%', '').trim());
    if (n == null) {
      ctl.text = _text(widget.value);
      return;
    }
    final v = (n / 100).clamp(widget.min, widget.max);
    ctl.text = _text(v);
    if ((v - widget.value).abs() > 0.0001) widget.onSet(v);
  }

  @override
  void dispose() {
    ctl.dispose();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 64,
          child: Field(controller: ctl, focusNode: focus, mono: true, onSubmitted: (_) => _apply()),
        ),
        const SizedBox(width: 4),
        Text('%', style: ts(c: tk.sec)),
      ],
    );
  }
}

/// Sable's logo (the same picture as the app's icon).
class SableLogo extends StatelessWidget {
  const SableLogo({super.key, this.size = 20});
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset('assets/icon.png', width: size, height: size, filterQuality: FilterQuality.medium);
}

class PanelBox extends StatelessWidget {
  const PanelBox({super.key, required this.child, this.padding = const EdgeInsets.all(10)});
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: tk.panel,
      borderRadius: BorderRadius.circular(lk.rPanel),
      border: Border.all(color: tk.line),
    ),
    child: child,
  );
}

/// 24 px round pill, for filters.
class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.active = false, this.negative = false, this.onTap, this.onClose, this.color});
  final String label;
  final bool active;
  final bool negative;
  final VoidCallback? onTap;
  final VoidCallback? onClose;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = color ?? (negative ? tk.danger : lk.acc);
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
        child: Container(
          height: 24,
          padding: EdgeInsets.only(left: 10, right: onClose == null ? 10 : 4),
          decoration: BoxDecoration(
            color: active ? Color.lerp(tk.raised, c, 0.2) : tk.raised,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: active ? c.withValues(alpha: 0.6) : tk.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (negative)
                Text(
                  'not ',
                  style: ts(size: lk.fontSize - 1, c: tk.danger, w: FontWeight.w600),
                ),
              Text(
                label,
                style: ts(size: lk.fontSize - 1, c: active ? tk.text : tk.sec, w: FontWeight.w600),
              ),
              if (onClose != null)
                GestureDetector(
                  onTap: onClose,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Icon(Icons.close, size: 13, color: tk.sec),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class TagChip extends StatelessWidget {
  const TagChip(this.name, this.color, {super.key, this.onTap, this.onRemove});
  final String name;
  final Color color;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      height: 20,
      padding: EdgeInsets.only(left: 8, right: onRemove == null ? 8 : 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            name,
            style: ts(size: lk.fontSize - 2, c: color, w: FontWeight.w600),
          ),
          if (onRemove != null)
            GestureDetector(
              onTap: onRemove,
              child: Icon(Icons.close, size: 12, color: color),
            ),
        ],
      ),
    ),
  );
}

/// Half-star rating, 0.5 to 5. Tapping the current value clears it.
class Stars extends StatelessWidget {
  const Stars({super.key, required this.value, this.onChanged, this.size = 18});
  final double value;
  final ValueChanged<double>? onChanged;
  final double size;
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          SizedBox(
            width: size,
            height: size,
            child: Stack(
              children: [
                Icon(
                  value >= i ? Icons.star_rounded : (value >= i - 0.5 ? Icons.star_half_rounded : Icons.star_outline_rounded),
                  size: size,
                  color: value >= i - 0.5 ? lk.acc : tk.faint,
                ),
                if (onChanged != null)
                  Row(
                    children: [
                      Expanded(child: _starHit(i - 0.5)),
                      Expanded(child: _starHit(i.toDouble())),
                    ],
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _starHit(double v) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onChanged!(value == v ? 0 : v)),
  );
}

class Progress extends StatelessWidget {
  const Progress({super.key, required this.value, this.height = 6});
  final double? value; // null = sliding bar
  final double height;
  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Container(
        height: height,
        color: tk.raised2,
        child: value == null
            ? const _Sliding()
            : FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: value!.clamp(0.0, 1.0),
                child: DecoratedBox(decoration: BoxDecoration(gradient: lk.grad)),
              ),
      ),
    );
  }
}

class _Sliding extends StatefulWidget {
  const _Sliding();
  @override
  State<_Sliding> createState() => _SlidingState();
}

class _SlidingState extends State<_Sliding> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: c,
    builder: (_, _) => FractionallySizedBox(
      alignment: Alignment(-1.4 + 2.8 * c.value, 0),
      widthFactor: 0.3,
      child: DecoratedBox(decoration: BoxDecoration(gradient: lk.grad)),
    ),
  );
}

// ---------------- dialogs and toasts ----------------

Future<bool> confirm(BuildContext context, String title, String body, {String confirmLabel = 'OK', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black54,
    builder: (c) => AppDialog(
      title: title,
      body: Text(body, style: ts(c: tk.sec)),
      actions: [
        Btn('Cancel', onTap: () => Navigator.pop(c, false)),
        Btn(confirmLabel, kind: danger ? BtnKind.danger : BtnKind.primary, onTap: () => Navigator.pop(c, true)),
      ],
      onEnter: () => Navigator.pop(c, true),
    ),
  );
  return r ?? false;
}

Future<String?> ask(BuildContext context, String title, {String? body, String initial = '', String confirmLabel = 'OK'}) async {
  final ctl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    barrierColor: Colors.black54,
    builder: (c) => AppDialog(
      title: title,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (body != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(body, style: ts(c: tk.sec)),
            ),
          Field(controller: ctl, autofocus: true, onSubmitted: (v) => Navigator.pop(c, v.trim())),
        ],
      ),
      actions: [
        Btn('Cancel', onTap: () => Navigator.pop(c)),
        Btn.primary(confirmLabel, onTap: () => Navigator.pop(c, ctl.text.trim())),
      ],
    ),
  );
}

class AppDialog extends StatelessWidget {
  const AppDialog({super.key, required this.title, required this.body, required this.actions, this.width = 440, this.onEnter});
  final String title;
  final Widget body;
  final List<Widget> actions;
  final double width;
  final VoidCallback? onEnter;
  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {if (onEnter != null) const SingleActivator(LogicalKeyboardKey.enter): onEnter!},
      child: Focus(
        autofocus: true,
        child: Dialog(
          backgroundColor: tk.panel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(lk.rPanel),
            side: BorderSide(color: tk.line2),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: ts(size: lk.fontSize + 2, w: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                  Flexible(child: body),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [for (final a in actions) Padding(padding: const EdgeInsets.only(left: 8), child: a)],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum ToastKind { ok, error, info }

class Toasts extends ChangeNotifier {
  Toasts._();
  static final Toasts I = Toasts._();
  final List<(String, ToastKind, int)> items = [];
  int _id = 0;
  void show(String msg, [ToastKind kind = ToastKind.ok]) {
    final id = ++_id;
    items.add((msg, kind, id));
    notifyListeners();
    Timer(Duration(seconds: msg.length > 60 ? 7 : 4), () {
      items.removeWhere((e) => e.$3 == id);
      notifyListeners();
    });
  }
}

void toast(String msg, [ToastKind kind = ToastKind.ok]) => Toasts.I.show(msg, kind);

class ToastLayer extends StatelessWidget {
  const ToastLayer({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Toasts.I,
      builder: (_, _) => Positioned(
        right: 16,
        bottom: 52,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final t in Toasts.I.items)
              Container(
                margin: const EdgeInsets.only(top: 8),
                constraints: const BoxConstraints(maxWidth: 420),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: tk.panel,
                  borderRadius: BorderRadius.circular(lk.rPanel),
                  border: Border.all(color: tk.line2),
                  boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 16, offset: Offset(0, 6))],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      switch (t.$2) {
                        ToastKind.ok => Icons.check_circle_outline,
                        ToastKind.error => Icons.error_outline,
                        ToastKind.info => Icons.info_outline,
                      },
                      size: 16,
                      color: switch (t.$2) {
                        ToastKind.ok => tk.ok,
                        ToastKind.error => tk.danger,
                        ToastKind.info => lk.acc,
                      },
                    ),
                    const SizedBox(width: 8),
                    Flexible(child: Text(t.$1, style: ts())),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text, this.action});
  final IconData icon;
  final String text;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 28, color: tk.faint),
        const SizedBox(height: 10),
        Text(
          text,
          style: ts(c: tk.sec),
          textAlign: TextAlign.center,
        ),
        if (action != null) ...[const SizedBox(height: 12), action!],
      ],
    ),
  );
}

class Banner1 extends StatelessWidget {
  const Banner1({super.key, required this.icon, required this.lead, required this.text, this.action});
  final IconData icon;
  final String lead;
  final String text;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(
      color: Color.lerp(tk.panel, lk.acc, 0.06),
      borderRadius: BorderRadius.circular(lk.rPanel),
      border: Border.all(color: lk.acc.withValues(alpha: 0.26)),
    ),
    child: Row(
      children: [
        Icon(icon, size: 16, color: lk.acc),
        const SizedBox(width: 8),
        Text(lead, style: ts(w: FontWeight.w600)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: ts(c: tk.sec),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (action != null) action!,
      ],
    ),
  );
}

String dateText(int epochSec) {
  if (epochSec <= 0) return 'date unknown';
  final d = DateTime.fromMillisecondsSinceEpoch(epochSec * 1000);
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

String timeText(int epochSec) {
  final d = DateTime.fromMillisecondsSinceEpoch(epochSec * 1000);
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

/// A colour picker: hue, saturation and brightness sliders, a hex box and a preview.
Future<Color?> pickColour(BuildContext context, Color start, String title) {
  return showDialog<Color>(
    context: context,
    barrierColor: Colors.black54,
    builder: (_) => _ColourDialog(start: start, title: title),
  );
}

class _ColourDialog extends StatefulWidget {
  const _ColourDialog({required this.start, required this.title});
  final Color start;
  final String title;
  @override
  State<_ColourDialog> createState() => _ColourDialogState();
}

class _ColourDialogState extends State<_ColourDialog> {
  late HSVColor hsv = HSVColor.fromColor(widget.start);
  late final hex = TextEditingController(text: _hex(widget.start));

  static String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  void _set(HSVColor v) => setState(() {
    hsv = v;
    hex.text = _hex(v.toColor());
  });

  Widget _track(String label, double value, double max, List<Color> colors, ValueChanged<double> on) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        SizedBox(
          width: 90,
          child: Text(label, style: ts(c: tk.sec)),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              void at(double x) => on((x / c.maxWidth).clamp(0.0, 1.0) * max);
              return GestureDetector(
                onTapDown: (d) => at(d.localPosition.dx),
                onHorizontalDragUpdate: (d) => at(d.localPosition.dx),
                child: SizedBox(
                  height: 22,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: colors),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: tk.line2),
                          ),
                        ),
                      ),
                      Positioned(
                        left: (value / max) * c.maxWidth - 9,
                        top: 2,
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: hsv.toColor(),
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4)],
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
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = hsv.toColor();
    return AppDialog(
      title: widget.title,
      width: 460,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 80,
                height: 48,
                decoration: BoxDecoration(
                  color: widget.start,
                  borderRadius: const BorderRadius.horizontal(left: Radius.circular(8)),
                ),
              ),
              Container(
                width: 80,
                height: 48,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: const BorderRadius.horizontal(right: Radius.circular(8)),
                ),
              ),
              const SizedBox(width: 12),
              Text('Before · after', style: ts(c: tk.faint, size: 12)),
              const Spacer(),
              SizedBox(
                width: 110,
                child: Field(
                  controller: hex,
                  mono: true,
                  onChanged: (v) {
                    final t = v.replaceAll('#', '').trim();
                    if (RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(t)) {
                      setState(() => hsv = HSVColor.fromColor(Color(int.parse('FF$t', radix: 16))));
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _track('Hue', hsv.hue, 360, [
            for (var h = 0; h <= 360; h += 60) HSVColor.fromAHSV(1, h.toDouble(), 1, 1).toColor(),
          ], (v) => _set(hsv.withHue(v.clamp(0, 359.9)))),
          _track('Colourfulness', hsv.saturation, 1, [
            hsv.withSaturation(0).toColor(),
            hsv.withSaturation(1).toColor(),
          ], (v) => _set(hsv.withSaturation(v))),
          _track('Brightness', hsv.value, 1, [Colors.black, hsv.withValue(1).toColor()], (v) => _set(hsv.withValue(v))),
        ],
      ),
      actions: [
        Btn('Cancel', onTap: () => Navigator.pop(context)),
        Btn.primary('Use this colour', onTap: () => Navigator.pop(context, c)),
      ],
    );
  }
}

/// Mouse-wheel scrolling like a web browser: each notch moves about 120
/// pixels, glided over a few frames; spinning the wheel quickly piles the
/// notches up so it covers ground fast, and the motion never restarts or
/// stutters between notches. Touch, trackpads and dragging work as usual.
class SmoothScroll extends ScrollController {
  SmoothScroll({this.speed = 2.6, this.ctrlZooms = false});

  /// True while a wheel scroll is gliding (and a moment after).
  static bool wheeling = false;
  static Timer? _wheelEnd;
  static void _wheel() {
    wheeling = true;
    _wheelEnd?.cancel();
    _wheelEnd = Timer(const Duration(milliseconds: 350), () => wheeling = false);
  }

  final double speed;

  /// Ctrl+wheel is used for something else (such as cover size).
  final bool ctrlZooms;

  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics, ScrollContext context, ScrollPosition? oldPosition) =>
      _SmoothPosition(this, physics: physics, context: context, oldPosition: oldPosition, debugLabel: debugLabel);
}

class _SmoothPosition extends ScrollPositionWithSingleContext {
  _SmoothPosition(this.owner, {required super.physics, required super.context, super.oldPosition, super.debugLabel});
  final SmoothScroll owner;
  Ticker? _ticker;
  double _goal = 0, _x = 0, _v = 0;
  Duration _last = Duration.zero;
  bool _gliding = false;
  DateTime _lastNotch = DateTime(0);
  int _streak = 0;

  @override
  void pointerScroll(double delta) {
    if (delta == 0) return;
    if (owner.ctrlZooms && HardwareKeyboard.instance.isControlPressed) return;
    if (!hasContentDimensions) return;
    SmoothScroll._wheel();
    // Turning the wheel quickly goes further with each notch (up to 3 times).
    final now = DateTime.now();
    _streak = now.difference(_lastNotch) < const Duration(milliseconds: 140) ? _streak + 1 : 0;
    _lastNotch = now;
    final boost = 1 + math.min(_streak, 8) * 0.25;
    if (!_gliding) {
      _x = pixels;
      _v = 0;
      _goal = pixels;
    } else if ((delta > 0) != (_goal > _x)) {
      // Turning the other way: from where it is now, at rest.
      _goal = _x;
      _v = 0;
    }
    _goal = (_goal + delta * owner.speed * boost).clamp(minScrollExtent, maxScrollExtent);
    if ((_goal - _x).abs() < 0.5) return;
    _ticker ??= context.vsync.createTicker(_tick);
    if (!_ticker!.isActive) {
      _last = Duration.zero;
      _gliding = true;
      _ticker!.start();
    }
  }

  // A critically damped spring pulls the list toward where it's heading: it
  // speeds up smoothly from rest (no sudden lurch at the start of a notch),
  // keeps its speed when more notches come, and settles without overshooting.
  static const _w = 24.0; // how stiff: about 90% of the way in 0.16 s
  void _tick(Duration now) {
    // Something else took over (a drag, the scrollbar, a jump).
    if (!_gliding || activity is! IdleScrollActivity || !hasContentDimensions) return _stop();
    final dt = (_last == Duration.zero ? 16.0 : (now - _last).inMicroseconds / 1000.0).clamp(1.0, 50.0) / 1000.0;
    _last = now;
    final goal = _goal.clamp(minScrollExtent, maxScrollExtent);
    final steps = (dt / 0.004).ceil();
    final h = dt / steps;
    for (var i = 0; i < steps; i++) {
      final a = _w * _w * (goal - _x) - 2 * _w * _v;
      _v += a * h;
      _x += _v * h;
    }
    if (_x <= minScrollExtent || _x >= maxScrollExtent) {
      _x = _x.clamp(minScrollExtent, maxScrollExtent);
      _v = 0;
    }
    SmoothScroll._wheel();
    if ((goal - _x).abs() < 0.5 && _v.abs() < 8) {
      jumpTo(_snap(goal));
      return _stop();
    }
    // Each step lands on a whole screen pixel, so pictures don't shimmer.
    jumpTo(_snap(_x));
  }

  double get _dpr => WidgetsBinding.instance.platformDispatcher.views.first.devicePixelRatio;
  double _snap(double v) => (v * _dpr).roundToDouble() / _dpr;

  void _stop() {
    _gliding = false;
    _v = 0;
    _ticker?.stop();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }
}

/// Gives a scrollable its own [SmoothScroll] (kept across rebuilds).
class Smooth extends StatefulWidget {
  const Smooth({super.key, required this.builder, this.speed = 2.6});
  final Widget Function(ScrollController controller) builder;
  final double speed;
  @override
  State<Smooth> createState() => _SmoothState();
}

class _SmoothState extends State<Smooth> {
  late final SmoothScroll c = SmoothScroll(speed: widget.speed);
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(c);
}

/// A main page (history, stats, settings): a margin round it, and on the PC a
/// readable width in the middle of the window.
class PageFrame extends StatelessWidget {
  const PageFrame({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (isPhone) return Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 8), child: child);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1240),
        child: Padding(padding: const EdgeInsets.fromLTRB(32, 24, 32, 10), child: child),
      ),
    );
  }
}

/// A cover that grows a touch while hovered. It only sets up its animation
/// once it's first hovered, so a screenful of tiles costs nothing extra.
class HoverZoom extends StatefulWidget {
  const HoverZoom({super.key, required this.on, required this.child, this.scale = 1.05});
  final bool on;
  final Widget child;
  final double scale;
  @override
  State<HoverZoom> createState() => _HoverZoomState();
}

class _HoverZoomState extends State<HoverZoom> {
  bool used = false;
  @override
  Widget build(BuildContext context) {
    if (widget.on) used = true;
    if (!used) return widget.child;
    return AnimatedScale(
      scale: widget.on ? widget.scale : 1,
      duration: const Duration(milliseconds: 130),
      curve: Curves.easeOut,
      child: widget.child,
    );
  }
}

/// "A new Sable is out": shown at the bottom once an update is found, with a
/// button that opens its download page. Closed with ×, until the next start.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Updates.I,
    builder: (context, _) {
      final u = Updates.I;
      if (!u.available || u.dismissed) return const SizedBox.shrink();
      return Container(
        margin: EdgeInsets.fromLTRB(isPhone ? 8 : 12, 0, isPhone ? 8 : 12, 6),
        padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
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
              child: Text(
                'Sable ${u.latest} is out (you have $appVersion).',
                style: ts(w: FontWeight.w600),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Btn.primary('Update', icon: Icons.open_in_new, dense: true, onTap: u.openPage),
            const SizedBox(width: 4),
            IconBtn(Icons.close, tooltip: 'Not now', onTap: u.dismiss),
          ],
        ),
      );
    },
  );
}
