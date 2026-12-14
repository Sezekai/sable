import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sable/ui/widgets.dart';

void main() {
  testWidgets('wheel notches glide smoothly and pile up', (t) async {
    final c = SmoothScroll();
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ListView.builder(controller: c, itemExtent: 50, itemCount: 2000, itemBuilder: (_, i) => Text('$i')),
      ),
    );
    final p = t.getCenter(find.byType(ListView));
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await t.sendEventToBinding(mouse.hover(p));
    await t.sendEventToBinding(mouse.scroll(const Offset(0, 50)));
    // Starts gently (no lurch), speeds up, then settles without going past.
    final xs = <double>[];
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 16));
      xs.add(c.offset);
    }
    expect(xs.first, lessThan(30));
    for (var i = 1; i < xs.length; i++) {
      expect(xs[i], greaterThanOrEqualTo(xs[i - 1]));
    }
    expect(xs.last, closeTo(130, 1));
    // Steps between frames never jump: the biggest step is a fraction of the notch.
    var biggest = 0.0;
    for (var i = 1; i < xs.length; i++) {
      biggest = biggest > xs[i] - xs[i - 1] ? biggest : xs[i] - xs[i - 1];
    }
    expect(biggest, lessThan(40));
    // Quick notches go further each.
    for (var i = 0; i < 10; i++) {
      await t.sendEventToBinding(mouse.scroll(const Offset(0, 50)));
      await t.pump(const Duration(milliseconds: 16));
    }
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(c.offset, greaterThan(130 + 10 * 130));
    await t.pump(const Duration(milliseconds: 400));
  });
}
