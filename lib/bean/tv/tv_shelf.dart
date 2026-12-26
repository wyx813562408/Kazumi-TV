import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kazumi/bean/card/network_img_layer.dart';
import 'package:kazumi/bean/tv/tv_spotlight.dart';
import 'package:kazumi/bean/tv/tv_style.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';

/// The header and filters stay fixed while the two rows of posters scroll.
class TvShelf extends StatefulWidget {
  const TvShelf({
    super.key,
    required this.items,
    required this.section,
    required this.onOpen,
    this.filters = const [],
    this.dayLabels = const {},
    required this.empty,
    this.emptyTitle,
    this.showRating = true,
    this.onLoadMore,
    this.loading = false,
  });

  final List<BangumiItem> items;
  final Object section;
  final ValueChanged<BangumiItem> onOpen;
  final List<Widget> filters;
  final Map<int, String> dayLabels;
  final Widget empty;
  final String? emptyTitle;
  final bool showRating;
  final VoidCallback? onLoadMore;
  final bool loading;

  @override
  State<TvShelf> createState() => _TvShelfState();
}

class _TvShelfState extends State<TvShelf> {
  static const columns = 8;
  static const rows = 2;
  final _grid = FocusNode(canRequestFocus: false);
  final _filters = FocusNode(canRequestFocus: false);
  final _nodes = <int, FocusNode>{};
  FocusNode _node(int index) => _nodes.putIfAbsent(index, FocusNode.new);
  int _index = 0;
  int _top = 0;
  int? _prefetchedAt;
  int get _rowCount => (widget.items.length + columns - 1) ~/ columns;

  TvBrowseStorage? _storage;
  bool _restored = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final storage = TvBrowseStorage.of(context);
    if (_storage?.tab != storage?.tab) _restored = false;
    _storage = storage;
    _restore();
  }

  void _restore() {
    if (_restored || widget.items.isEmpty) return;
    _restored = true;
    final storage = _storage;
    if (storage == null) return;
    final saved = storage.bucket.readState(
      context,
      identifier: (storage.tab, widget.section),
    );
    if (saved is! (int, int)) return;
    final index = widget.items.indexWhere((item) => item.id == saved.$1);
    if (index < 0) return;
    _index = index;
    _top = (index ~/ columns - saved.$2).clamp(
      0,
      math.max(0, _rowCount - rows),
    );
  }

  @override
  void didUpdateWidget(TvShelf oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.section != oldWidget.section) {
      _index = _top = 0;
      _restored = false;
      _prefetchedAt = null;
    } else if (widget.items.length < oldWidget.items.length) {
      _index = math.min(_index, math.max(0, widget.items.length - 1));
      _top = math.min(_top, math.max(0, _rowCount - rows));
      _prefetchedAt = null;
      _restored = false;
    }
    _restore();
  }

  @override
  void dispose() {
    _filters.dispose();
    _grid.dispose();
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  void _fetchMore({bool retry = false}) {
    if (widget.onLoadMore == null || widget.loading) return;
    if (!retry && _prefetchedAt == widget.items.length) return;
    _prefetchedAt = widget.items.length;
    widget.onLoadMore!();
  }

  void _select(int index) {
    if (_index == index || index >= widget.items.length) return;
    final row = index ~/ columns;
    setState(() {
      _index = index;
      _top = _top.clamp(math.max(0, row - rows + 1), row);
    });
    final storage = _storage;
    storage?.bucket.writeState(
      context,
      (widget.items[index].id, row - _top),
      identifier: (storage.tab, widget.section),
    );
    // Start the next batch with two rows left. Empty responses are retried
    // only on an explicit press at the end, never in a build or repeat loop.
    if (index + 2 * columns >= widget.items.length) _fetchMore();
  }

  KeyEventResult _move(FocusNode node, KeyEvent event) {
    final delta = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      LogicalKeyboardKey.arrowUp => -columns,
      LogicalKeyboardKey.arrowDown => columns,
      LogicalKeyboardKey.pageDown ||
      LogicalKeyboardKey.channelDown => rows * columns,
      LogicalKeyboardKey.pageUp ||
      LogicalKeyboardKey.channelUp => -rows * columns,
      _ => 0,
    };
    if (delta == 0) return KeyEventResult.ignored;
    if (delta == -columns && _index < columns) {
      final active = TvEntry.activeIn(_filters.traversalDescendants);
      if (active == null) return KeyEventResult.ignored;
      if (event is! KeyUpEvent) active.requestFocus();
      return KeyEventResult.handled;
    }
    if (event is KeyUpEvent) return KeyEventResult.handled;
    final last = widget.items.length - 1;
    // Preserve columns on page jumps; horizontal keys stop at row edges.
    if ((delta == 1 && _index % columns == columns - 1) ||
        (delta == -1 && _index % columns == 0)) {
      if (_index == last && delta == 1 && event is KeyDownEvent) {
        _fetchMore(retry: true);
      }
      return KeyEventResult.handled;
    }
    final next = delta.abs() > columns
        ? math.min(
            last,
            (_index ~/ columns + delta ~/ columns).clamp(0, _rowCount - 1) *
                    columns +
                _index % columns,
          )
        : (_index + delta).clamp(0, last);
    if (next == _index ||
        (delta == columns && _index ~/ columns == last ~/ columns)) {
      if (delta > 0 && event is KeyDownEvent) _fetchMore(retry: true);
      return KeyEventResult.handled;
    }
    _select(next);
    // The next row is mounted, even at an edge. Move focus in the same key
    // event as the preview. Never queue a callback that can steal focus back.
    _node(next).requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final scale = TvStyle.scale(context);
    final edge = TvStyle.inset(context);
    final item = widget.items.elementAtOrNull(_index);
    final heroHeight = MediaQuery.sizeOf(context).height * .29;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.28,
      child: ColoredBox(
        color: TvStyle.background,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: heroHeight + 47 * scale,
              child: TvArtwork(
                url: item == null ? '' : tvCover(item, large: true),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(edge, 0, edge, 14 * scale),
              child: Column(
                children: [
                  SizedBox(
                    height: heroHeight,
                    child: Padding(
                      padding: EdgeInsets.only(top: TvStyle.header(context)),
                      child: item == null
                          ? Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                widget.emptyTitle ?? '',
                                style: TextStyle(
                                  fontSize: 32 * scale,
                                  color: TvStyle.text,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            )
                          : TvSpotlight(
                              item: item,
                              day: widget.dayLabels[item.id],
                              showRating: widget.showRating,
                            ),
                    ),
                  ),
                  SizedBox(height: 42 * scale, child: _toolbar(scale)),
                  Expanded(
                    child: item == null
                        ? Align(
                            alignment: const Alignment(0, -.35),
                            child: widget.loading
                                ? const CircularProgressIndicator()
                                : Focus(
                                    canRequestFocus: false,
                                    onKeyEvent: (_, event) {
                                      if (event.logicalKey !=
                                          LogicalKeyboardKey.arrowUp) {
                                        return KeyEventResult.ignored;
                                      }
                                      final active = TvEntry.activeIn(
                                        _filters.traversalDescendants,
                                      );
                                      if (active == null) {
                                        return KeyEventResult.ignored;
                                      }
                                      if (event is! KeyUpEvent) {
                                        active.requestFocus();
                                      }
                                      return KeyEventResult.handled;
                                    },
                                    child: DefaultTextStyle.merge(
                                      style: TextStyle(
                                        color: TvStyle.muted,
                                        fontSize: 18 * scale,
                                      ),
                                      child: widget.empty,
                                    ),
                                  ),
                          )
                        : Focus(
                            focusNode: _grid,
                            canRequestFocus: false,
                            onKeyEvent: _move,
                            child: _wall(scale),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolbar(double scale) => Row(
    children: [
      if (widget.filters.isNotEmpty)
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * .64,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Focus(
              focusNode: _filters,
              canRequestFocus: false,
              onKeyEvent: (node, event) {
                final key = event.logicalKey;
                if (key == LogicalKeyboardKey.arrowLeft ||
                    key == LogicalKeyboardKey.arrowRight) {
                  final choices = node.traversalDescendants.toList();
                  final i = choices.indexWhere((choice) => choice.hasFocus);
                  if (i < 0) return KeyEventResult.ignored;
                  final next =
                      i + (key == LogicalKeyboardKey.arrowLeft ? -1 : 1);
                  if (event is! KeyUpEvent &&
                      next >= 0 &&
                      next < choices.length) {
                    choices[next].requestFocus();
                  }
                  return KeyEventResult.handled;
                }
                if (widget.items.isEmpty ||
                    (key != LogicalKeyboardKey.arrowDown &&
                        key != LogicalKeyboardKey.select &&
                        key != LogicalKeyboardKey.enter)) {
                  return KeyEventResult.ignored;
                }
                if (event is KeyDownEvent) _node(_index).requestFocus();
                return KeyEventResult.handled;
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: widget.filters,
              ),
            ),
          ),
        ),
      if (widget.filters.isEmpty) ...[
        Icon(
          Icons.local_fire_department_rounded,
          size: 21 * scale,
          color: TvStyle.accent,
        ),
        SizedBox(width: 5 * scale),
        Text(
          '人气推荐',
          style: TextStyle(
            fontSize: 18 * scale,
            color: TvStyle.text,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
      const Spacer(),
      if (widget.loading && widget.items.isNotEmpty)
        Padding(
          padding: EdgeInsets.only(right: 10 * scale),
          child: SizedBox.square(
            dimension: 14 * scale,
            child: const CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      if (widget.items.isNotEmpty)
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '${_index + 1}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: TvStyle.text,
                ),
              ),
              TextSpan(text: ' / ${widget.items.length}'),
            ],
          ),
          semanticsLabel: '第 ${_index + 1} 部，共 ${widget.items.length} 部',
          style: TextStyle(
            fontSize: 14 * scale,
            color: TvStyle.muted,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
    ],
  );

  // A page key jumps two rows. Keep those targets attached for immediate
  // requestFocus, but outside ordinary traversal until they are visible.
  Widget _wall(double scale) => LayoutBuilder(
    builder: (context, size) {
      final height = size.maxHeight / rows;
      final first = math.max(0, _top - rows);
      final end = math.min(_rowCount, _top + rows * 2);
      return Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          for (int row = first; row < end; row++)
            Positioned(
              key: ValueKey((widget.section, row)),
              top: height * (row - _top),
              left: 0,
              right: 0,
              height: height,
              child: ExcludeSemantics(
                excluding: row < _top || row >= _top + rows,
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 6 * scale),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (int col = 0; col < columns; col++) ...[
                        if (col > 0) SizedBox(width: 13 * scale),
                        Expanded(child: _tile(row * columns + col, scale)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );

  Widget _tile(int index, double scale) {
    if (index >= widget.items.length) return const SizedBox.shrink();
    final item = widget.items[index];
    final day = widget.dayLabels[item.id];
    final startsDay =
        day != null &&
        (index == 0 ||
            index == _top * columns ||
            day != widget.dayLabels[widget.items[index - 1].id]);
    final title = item.nameCn.isEmpty ? item.name : item.nameCn;
    // Offscreen focus targets must not compete with visible image requests.
    final row = index ~/ columns;
    final visible = row >= _top && row < _top + rows;
    // Set this on the node itself: an ancestor's traversal exclusion can
    // otherwise stick to the InkWell after its row comes back on screen.
    final focus = _node(index)..skipTraversal = !visible;
    return ListenableBuilder(
      listenable: focus,
      builder: (_, cover) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: AnimatedScale(
              scale: focus.hasFocus && !MediaQuery.disableAnimationsOf(context)
                  ? 1.035
                  : 1,
              duration: TvStyle.motion(context, 105),
              curve: Curves.easeOut,
              child: cover!,
            ),
          ),
          SizedBox(height: 6 * scale),
          SizedBox(
            height: 36 * scale,
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: focus.hasFocus ? TvStyle.accent : TvStyle.text,
                fontSize: 14.5 * scale,
                fontWeight: focus.hasFocus ? FontWeight.w700 : FontWeight.w500,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
      child: TvEntry(
        active: index == _index && widget.filters.isEmpty,
        child: Material(
          color: TvStyle.surface,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(8 * scale),
          child: Semantics(
            button: true,
            label: day == null ? title : '$title，${day}放送',
            child: InkWell(
              focusNode: focus,
              focusColor: Colors.transparent,
              onFocusChange: (focused) {
                if (focused && mounted) _select(index);
              },
              onTap: () => widget.onOpen(item),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (visible)
                    LayoutBuilder(
                      builder: (_, size) => NetworkImgLayer(
                        src: tvCover(item),
                        width: size.maxWidth,
                        height: size.maxHeight,
                        alignment: const Alignment(0, -.38),
                        borderRadius: BorderRadius.zero,
                        filterQuality: FilterQuality.low,
                        origAspectRatio: .7,
                      ),
                    ),
                  if (startsDay)
                    Positioned(
                      left: 0,
                      top: 0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: day == '今天'
                              ? TvStyle.accent
                              : const Color(0xef0b0e19),
                          borderRadius: BorderRadius.only(
                            bottomRight: Radius.circular(8 * scale),
                          ),
                        ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 8 * scale,
                            vertical: 4 * scale,
                          ),
                          child: Text(
                            day,
                            style: TextStyle(
                              color: day == '今天'
                                  ? TvStyle.background
                                  : TvStyle.text,
                              fontSize: 13 * scale,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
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

class TvFilter extends StatelessWidget {
  const TvFilter({
    super.key,
    required this.selected,
    required this.label,
    required this.onPressed,
  });
  final bool selected;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scale = TvStyle.scale(context);
    return Padding(
      padding: EdgeInsets.only(right: scale * 5),
      child: TvEntry(
        active: selected,
        child: TextButton(
          style: TextButton.styleFrom(
            minimumSize: Size(56 * scale, 34 * scale),
            padding: EdgeInsets.symmetric(horizontal: 9 * scale),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            foregroundColor: selected ? TvStyle.accent : TvStyle.muted,
            backgroundColor: selected ? TvStyle.panel : Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            textStyle: TextStyle(
              fontSize: 16 * scale,
              fontWeight: FontWeight.w600,
            ),
          ),
          onFocusChange: (focused) {
            if (focused && !selected) onPressed();
          },
          onPressed: onPressed,
          child: Semantics(selected: selected, child: Text(label)),
        ),
      ),
    );
  }
}
