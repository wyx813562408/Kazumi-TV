import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:kazumi/bean/tv/tv_style.dart';

/// One pointer-transparent outline above the Navigator, including its dialogs.
class TvFocusFrame extends StatefulWidget {
  const TvFocusFrame({super.key, required this.child});

  final Widget child;

  @override
  State<TvFocusFrame> createState() => _TvFocusFrameState();
}

class _TvFocusFrameState extends State<TvFocusFrame> {
  final _paintKey = GlobalKey();
  late final TvFocusPainter _painter = TvFocusPainter(
    () => context.findRenderObject(),
  );
  late int _callback;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_invalidate);
    _callback = WidgetsBinding.instance.scheduleFrameCallback(
      _beforeFrame,
      scheduleNewFrame: false,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.cancelFrameCallbackWithId(_callback);
    FocusManager.instance.removeListener(_invalidate);
    _painter.dispose();
    super.dispose();
  }

  void _invalidate() =>
      _paintKey.currentContext?.findRenderObject()?.markNeedsPaint();

  // A nested scrollable or route can move inside its own repaint boundary.
  // Repaint only the overlay on frames Flutter is already going to produce.
  void _beforeFrame(Duration _) {
    if (!mounted) return;
    _invalidate();
    _callback = WidgetsBinding.instance.scheduleFrameCallback(
      _beforeFrame,
      rescheduling: true,
      scheduleNewFrame: false,
    );
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      IgnorePointer(
        child: RepaintBoundary(
          key: const Key('tv-focus-outline'),
          child: CustomPaint(key: _paintKey, painter: _painter),
        ),
      ),
    ],
  );
}

/// Resolve the target after this frame's layout and paint the ring immediately.
/// No rectangle from an earlier frame is used for drawing.
class TvFocusPainter extends CustomPainter {
  TvFocusPainter(this._frame);
  final RenderObject? Function() _frame;

  @visibleForTesting
  Rect? paintedBounds;

  final _border = BoxDecoration(
    borderRadius: BorderRadius.circular(13),
    border: Border.all(color: TvStyle.focus, width: 3),
    boxShadow: const [
      BoxShadow(
        color: Color(0xa6000311),
        blurRadius: 4,
        spreadRadius: 1,
        blurStyle: BlurStyle.outer,
      ),
      BoxShadow(
        color: Color(0x60847bff),
        blurRadius: 12,
        spreadRadius: 1,
        blurStyle: BlurStyle.outer,
      ),
    ],
  ).createBoxPainter();

  void dispose() => _border.dispose();

  @override
  void paint(Canvas canvas, Size size) {
    paintedBounds = null;
    final node = FocusManager.instance.primaryFocus;
    final context = node?.context;
    if (node is FocusScopeNode || context == null || !context.mounted) return;
    final frame = _frame();
    // TextField gives focus to its editor. Include padding and prefix icons,
    // but keep suffix action buttons independently focusable.
    final field = context.findAncestorWidgetOfExactType<EditableText>() != null
        ? context.findAncestorStateOfType<State<InputDecorator>>()
        : null;
    final target =
        field?.context.findRenderObject() ?? context.findRenderObject();
    if (target is! RenderBox ||
        !target.attached ||
        !target.hasSize ||
        frame == null ||
        !frame.attached ||
        target.size.shortestSide <= 1 ||
        (target.size.width >= size.width * .9 &&
            target.size.height >= size.height * .65)) {
      return;
    }
    final rect = MatrixUtils.transformRect(
      target.getTransformTo(frame),
      Offset.zero & target.size,
    );
    if (!rect.isFinite || rect.isEmpty || !rect.overlaps(Offset.zero & size))
      return;
    final bounds = rect.inflate(3);
    canvas.save();
    final viewport = RenderAbstractViewport.maybeOf(target);
    if (viewport != null) {
      final clip = MatrixUtils.transformRect(
        viewport.getTransformTo(frame),
        viewport.paintBounds,
      );
      canvas.clipRect(clip.inflate(3));
    }
    _border.paint(
      canvas,
      bounds.topLeft,
      ImageConfiguration(size: bounds.size),
    );
    canvas.restore();
    paintedBounds = bounds;
  }

  @override
  bool shouldRepaint(TvFocusPainter oldDelegate) => oldDelegate != this;
}
