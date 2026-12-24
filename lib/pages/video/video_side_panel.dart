import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:kazumi/bean/widget/side_panel_transition.dart';
import 'package:kazumi/pages/player/tv_playback_style.dart';
import 'package:kazumi/utils/tv.dart';

class VideoSidePanel extends StatefulWidget {
  const VideoSidePanel({
    super.key,
    required this.fullscreen,
    required this.child,
    this.disableAnimations = false,
    this.onOpened,
    this.onClosed,
    this.tvMode = isTv,
  });

  final bool fullscreen;
  final bool disableAnimations;
  final Widget child;
  final VoidCallback? onOpened;
  final VoidCallback? onClosed;
  final bool tvMode;

  @override
  State<VideoSidePanel> createState() => VideoSidePanelState();
}

class VideoSidePanelState extends State<VideoSidePanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: SidePanelTransition.duration,
  );
  late final Animation<double> _opacity =
      _animation.drive(CurveTween(curve: Curves.easeIn));
  final _panelFocus = FocusScopeNode(debugLabel: 'Video side panel');
  LocalHistoryEntry? _historyEntry;

  bool get _isOpening =>
      _animation.status == AnimationStatus.forward ||
      _animation.status == AnimationStatus.completed;

  void toggle() {
    if (_isOpening) {
      close();
    } else {
      if (widget.disableAnimations) {
        _animation.value = 1;
      } else {
        _animation.forward();
      }
      if (widget.tvMode) _openTvPanel();
      widget.onOpened?.call();
    }
  }

  Future<void> _openTvPanel() async {
    final route = ModalRoute.of(context);
    if (route != null) {
      // Back must dismiss this overlay before leaving fullscreen or playback.
      final entry = LocalHistoryEntry(
        impliesAppBarDismissal: false,
        onRemove: () {
          if (_historyEntry == null) return;
          _historyEntry = null;
          _hide();
        },
      );
      _historyEntry = entry;
      route.addLocalHistoryEntry(entry);
    }
    // Allow the selected episode to autofocus first. A lazy list may not
    // have built it yet, in which case the panel still needs a focus target.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_isOpening || route?.isCurrent == false) return;
    if (!_panelFocus.hasFocus) {
      (_panelFocus.traversalDescendants.firstOrNull ?? _panelFocus)
          .requestFocus();
    }
  }

  void close() {
    if (_historyEntry != null) {
      _historyEntry!.remove();
      return;
    }
    _hide();
  }

  void _hide() {
    if (widget.disableAnimations) {
      _animation.value = 0;
    } else {
      _animation.reverse();
    }
    widget.onClosed?.call();
  }

  void _detachHistory() {
    final entry = _historyEntry;
    _historyEntry = null;
    entry?.remove();
  }

  @override
  void didUpdateWidget(VideoSidePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Reset before rendering the new mode to avoid a sidebar flash.
    if (oldWidget.fullscreen != widget.fullscreen) {
      _detachHistory();
      _animation.value = 0;
    }
  }

  @override
  void dispose() {
    _detachHistory();
    _panelFocus.dispose();
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) => AnimatedBuilder(
          animation: _animation,
          builder: (context, child) {
            if (_animation.isDismissed) return const SizedBox.shrink();
            return Stack(
              alignment: Alignment.centerRight,
              children: [
                FadeTransition(
                  opacity: _opacity,
                  child: GestureDetector(
                    onTap: close,
                    child: SizedBox.expand(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [
                              Colors.black.withValues(alpha: widget.tvMode ? 0.18 : 0.5),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                SidePanelTransition(animation: _animation, child: child!),
              ],
            );
          },
          child: Container(
            // Keep space outside the panel for dismissal.
            width: widget.tvMode
                ? math.min(constraints.maxWidth * .9,
                    (constraints.maxWidth * .44).clamp(380.0, 580.0))
                : math.min(constraints.maxWidth * 0.9,
                    (constraints.maxWidth / 3).clamp(320.0, 420.0)),
            height: constraints.maxHeight,
            padding: widget.tvMode
                ? EdgeInsets.only(
                    right: constraints.maxWidth * .04,
                    top: constraints.maxHeight * .05,
                    bottom: constraints.maxHeight * .05,
                  )
                : null,
            child: Material(
              color: widget.tvMode
                  ? TvPlaybackStyle.surface
                  : Theme.of(context).colorScheme.surface,
              borderRadius: widget.tvMode
                  ? TvPlaybackStyle.radius
                  : const BorderRadiusDirectional.only(
                      topStart: Radius.circular(28),
                      bottomStart: Radius.circular(28),
                    ),
              clipBehavior: Clip.antiAlias,
              // Consume the hidden status-bar inset for the entire overlay.
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                removeLeft: true,
                child: SafeArea(
                  child: widget.tvMode
                      ? FocusScope(node: _panelFocus, child: widget.child)
                      : widget.child,
                ),
              ),
            ),
          ),
        ),
      );
}
