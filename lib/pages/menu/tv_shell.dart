import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kazumi/bean/tv/tv_style.dart';

/// The outlet has its own Navigator. Bridge the upper edge of that focus
/// scope to the tab bar and return to the last active content when possible.
class TvShell extends StatefulWidget {
  const TvShell({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
    required this.onOpen,
    required this.child,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final ValueChanged<String> onOpen;
  final Widget child;

  @override
  State<TvShell> createState() => TvShellState();
}

class TvShellState extends State<TvShell> {
  static const _labels = ['推荐', '放送表', '追番', '我的'];
  final _tabs = List.generate(_labels.length, (_) => FocusNode());
  final _search = FocusNode();
  final _history = FocusNode();
  final _content = FocusNode();
  final _shelfStorage = PageStorageBucket();
  bool _enterAfterSwitch = false;
  FocusNode? _lastItem;

  @override
  void initState() {
    super.initState();
    _restoreTab();
  }

  @override
  void didUpdateWidget(TvShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      _lastItem = null;
      if (_enterAfterSwitch) {
        _enterAfterSwitch = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _enterContent();
        });
      } else {
        _restoreTab();
      }
    }
  }

  void _restoreTab() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ModalRoute.isCurrentOf(context) != false) {
        _tabs[widget.selectedIndex].requestFocus();
      }
    });
  }

  @override
  void dispose() {
    for (final node in _tabs) {
      node.dispose();
    }
    _content.dispose();
    _search.dispose();
    _history.dispose();
    super.dispose();
  }

  void _enterContent() {
    final targets = _content.traversalDescendants.where(
      (n) =>
          n is! FocusScopeNode &&
          n.context?.findRenderObject()?.attached == true,
    );
    final item = targets.contains(_lastItem)
        ? _lastItem
        : TvEntry.activeIn(targets) ?? targets.firstOrNull;
    if (item == null) {
      _tabs[widget.selectedIndex].requestFocus();
    } else {
      FocusTraversalPolicy.defaultTraversalRequestFocusCallback(item);
    }
  }

  bool returnToTabs() {
    if (!_content.hasFocus) return false;
    _lastItem = FocusManager.instance.primaryFocus;
    _tabs[widget.selectedIndex].requestFocus();
    return true;
  }

  KeyEventResult _onContentKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || event.logicalKey != LogicalKeyboardKey.arrowUp) {
      return KeyEventResult.ignored;
    }
    final current = FocusManager.instance.primaryFocus;
    if (current == null ||
        current.context?.findAncestorWidgetOfExactType<EditableText>() !=
            null) {
      return KeyEventResult.ignored;
    }
    if (!current.focusInDirection(TraversalDirection.up)) {
      returnToTabs();
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _headerKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final controls = [_search, ..._tabs, _history];
    final index = controls.indexWhere((node) => node.hasFocus);
    if (index < 0) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      final step = key == LogicalKeyboardKey.arrowLeft ? -1 : 1;
      if (event is! KeyUpEvent) {
        final next = (index + step).clamp(0, controls.length - 1);
        if (next == index) return KeyEventResult.handled;
        _enterAfterSwitch = false;
        controls[next].requestFocus();
        // Search and history are actions, not tabs. Merely passing over
        // either end of the row must not push another route.
        if (next > 0 && next <= _tabs.length) widget.onSelect(next - 1);
      }
    } else if (key == LogicalKeyboardKey.arrowDown) {
      if (event is KeyDownEvent) {
        if (index > 0 &&
            index <= _tabs.length &&
            index - 1 != widget.selectedIndex) {
          _enterAfterSwitch = true;
          widget.onSelect(index - 1);
        } else {
          _enterContent();
        }
      }
    } else if (key != LogicalKeyboardKey.arrowUp) {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final scale = TvStyle.scale(context);
    final inset = TvStyle.inset(context);
    final height = TvStyle.header(context);
    return Scaffold(
      backgroundColor: TvStyle.background,
      body: CallbackShortcuts(
        bindings: {
          const SingleActivator(
            LogicalKeyboardKey.browserSearch,
            includeRepeats: false,
          ): () =>
              widget.onOpen('/search/'),
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              padding: EdgeInsets.only(
                top: widget.selectedIndex == 3 ? height : 0,
              ),
              child: Focus(
                canRequestFocus: false,
                focusNode: _content,
                onKeyEvent: _onContentKey,
                child: TvBrowseStorage(
                  bucket: _shelfStorage,
                  tab: widget.selectedIndex,
                  child: widget.child,
                ),
              ),
            ),
            Align(
              alignment: Alignment.topCenter,
              child: Focus(
                canRequestFocus: false,
                onKeyEvent: _headerKey,
                child: Container(
                  height: height,
                  padding: EdgeInsets.fromLTRB(inset, 6 * scale, inset, 0),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xe60b0e19),
                        Color(0x990b0e19),
                        Color(0x000b0e19),
                      ],
                      stops: [0, .65, 1],
                    ),
                  ),
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.3,
                    child: Center(
                      child: Row(
                        children: [
                          TvBrand(scale: scale),
                          const Spacer(),
                          _control(
                            _search,
                            '搜索',
                            scale,
                            icon: Icons.search_rounded,
                            onTap: () => widget.onOpen('/search/'),
                          ),
                          SizedBox(width: 10 * scale),
                          for (var i = 0; i < _labels.length; i++) ...[
                            SizedBox(width: 10 * scale),
                            _control(
                              _tabs[i],
                              _labels[i],
                              scale,
                              selected: widget.selectedIndex == i,
                              onTap: () => widget.selectedIndex == i
                                  ? _enterContent()
                                  : widget.onSelect(i),
                            ),
                          ],
                          const Spacer(),
                          _control(
                            _history,
                            '历史',
                            scale,
                            icon: Icons.history_rounded,
                            onTap: () => widget.onOpen('/settings/history/'),
                          ),
                          SizedBox(width: 14 * scale),
                          _Clock(scale: scale),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _control(
    FocusNode node,
    String label,
    double scale, {
    required VoidCallback onTap,
    IconData? icon,
    bool selected = false,
  }) => ListenableBuilder(
    listenable: node,
    builder: (_, _) {
      final focused = node.hasFocus;
      return Semantics(
        selected: icon == null ? selected : null,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            TextButton(
              focusNode: node,
              onPressed: onTap,
              style: TextButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                minimumSize: Size(74 * scale, 36 * scale),
                padding: EdgeInsets.symmetric(horizontal: 13 * scale),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                foregroundColor: focused ? TvStyle.background : TvStyle.text,
                backgroundColor: focused ? TvStyle.focus : Colors.transparent,
                // The bright fill is itself a focus indicator. A fade-out
                // would leave a second highlighted tab during key repeats.
                animationDuration: Duration.zero,
                textStyle: TextStyle(
                  fontSize: (icon == null ? 18 : 16) * scale,
                  fontWeight: selected || focused
                      ? FontWeight.w700
                      : FontWeight.w500,
                  shadows: focused
                      ? null
                      : const [Shadow(blurRadius: 5, color: Colors.black87)],
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 20 * scale),
                    SizedBox(width: 5 * scale),
                  ],
                  Text(label),
                ],
              ),
            ),
            if (selected && !focused)
              Positioned(
                bottom: -1 * scale,
                child: Container(
                  width: 22 * scale,
                  height: 3 * scale,
                  decoration: BoxDecoration(
                    color: TvStyle.accent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _Clock extends StatefulWidget {
  const _Clock({required this.scale});
  final double scale;

  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _tick();
  }

  void _tick() {
    _timer = Timer(Duration(seconds: 60 - DateTime.now().second), () {
      setState(_tick);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final time = TimeOfDay.now();
    return Text(
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
      style: TextStyle(
        color: TvStyle.text,
        fontSize: 17 * widget.scale,
        fontFeatures: const [FontFeature.tabularFigures()],
        fontWeight: FontWeight.w500,
        shadows: const [Shadow(color: Colors.black87, blurRadius: 6)],
      ),
    );
  }
}
