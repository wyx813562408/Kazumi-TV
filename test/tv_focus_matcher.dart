import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kazumi/bean/tv/tv_focus_frame.dart';

/// Inspect the last rendered frame, rather than recalculating focus after paint.
Rect outline(WidgetTester tester) {
  final overlay = find.descendant(
    of: find.byKey(const Key('tv-focus-outline')),
    matching: find.byType(CustomPaint),
  );
  final painter =
      tester.widget<CustomPaint>(overlay).painter! as TvFocusPainter;
  expect(
    painter.paintedBounds,
    isNotNull,
    reason: 'The focused control has a visible outline',
  );
  return painter.paintedBounds!;
}
