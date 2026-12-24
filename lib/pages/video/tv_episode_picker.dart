import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kazumi/modules/roads/road_module.dart';
import 'package:kazumi/pages/player/tv_playback_style.dart';

/// A fixed page of targets keeps D-pad focus attached when changing pages or
/// switching to a provider with a different episode count.
class TvEpisodePicker extends StatefulWidget {
  const TvEpisodePicker({
    super.key,
    required this.title,
    required this.roads,
    required this.selectedRoad,
    required this.selectedEpisode,
    required this.onEpisodeSelected,
  });

  final String title;
  final List<Road> roads;
  final int selectedRoad;
  final int selectedEpisode;
  final void Function(int episode, int road) onEpisodeSelected;

  @override
  State<TvEpisodePicker> createState() => _TvEpisodePickerState();
}

class _TvEpisodePickerState extends State<TvEpisodePicker> {
  static const _columns = 4;
  static const _rows = 3;
  static const _pageSize = _columns * _rows;
  final _route = FocusNode();
  final _range = FocusNode();
  final _slots = List.generate(_pageSize, (_) => FocusNode());

  late int _road = widget.selectedRoad.clamp(
    0,
    math.max(0, widget.roads.length - 1),
  );
  late int _index = (widget.selectedEpisode - 1).clamp(
    0,
    math.max(0, _count - 1),
  );

  Road get _currentRoad => widget.roads[_road];
  int get _count => widget.roads.isEmpty ? 0 : _currentRoad.data.length;
  int get _start => _index ~/ _pageSize * _pageSize;
  bool get _multiple => widget.roads.length > 1;
  bool get _paged => _count > _pageSize;

  @override
  void dispose() {
    _route.dispose();
    _range.dispose();
    for (final node in _slots) {
      node.dispose();
    }
    super.dispose();
  }

  void _focusEpisode(int index) {
    if (_count == 0) return;
    final next = index.clamp(0, _count - 1);
    final changePage = next ~/ _pageSize != _index ~/ _pageSize;
    setState(() => _index = next);
    if (changePage) {
      // On the last page some slots may disappear. Request only after
      // rebuilding, and never take focus back from an already closed panel.
      final scope = FocusScope.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scope.hasFocus) {
          _slots[_index % _pageSize].requestFocus();
        }
      });
    } else {
      _slots[_index % _pageSize].requestFocus();
    }
  }

  KeyEventResult _move(FocusNode _, KeyEvent event) {
    final key = event.logicalKey;
    final dx = key == LogicalKeyboardKey.arrowLeft
        ? -1
        : key == LogicalKeyboardKey.arrowRight
        ? 1
        : 0;
    final up = key == LogicalKeyboardKey.arrowUp;
    final down = key == LogicalKeyboardKey.arrowDown;
    if (dx == 0 && !up && !down) return KeyEventResult.ignored;
    if (event is KeyUpEvent) return KeyEventResult.handled;
    if (_route.hasPrimaryFocus) {
      if (dx != 0) {
        setState(() {
          _road = (_road + dx) % widget.roads.length;
          _index = (widget.selectedEpisode - 1).clamp(
            0,
            math.max(0, _count - 1),
          );
        });
      } else if (down) {
        if (_paged) {
          _range.requestFocus();
        } else {
          _focusEpisode(_index);
        }
      }
    } else if (_range.hasPrimaryFocus) {
      if (dx != 0) {
        final pages = (_count + _pageSize - 1) ~/ _pageSize;
        setState(
          () => _index = ((_index ~/ _pageSize + dx) % pages) * _pageSize,
        );
      } else if (up && _multiple) {
        _route.requestFocus();
      } else if (down) {
        _focusEpisode(_index);
      }
    } else if (up && _index - _start < _columns && (_paged || _multiple)) {
      (_paged ? _range : _route).requestFocus();
    } else if (dx != 0) {
      _focusEpisode(_index + dx);
    } else if ((up && _index >= _columns) ||
        (down && (_index ~/ _columns + 1) * _columns < _count)) {
      _focusEpisode(_index + (up ? -_columns : _columns));
    }
    return KeyEventResult.handled;
  }

  Widget _selector(FocusNode node, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: SizedBox(
      height: 46,
      child: FilledButton(
        focusNode: node,
        autofocus: node == _route && _count == 0,
        style: TvPlaybackStyle.button(),
        onPressed: () => _focusEpisode(_index),
        child: Row(
          children: [
            const Icon(Icons.chevron_left_rounded),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17),
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    ),
  );

  Widget _episode(int slot) {
    final index = _start + slot;
    if (index >= _count) return const SizedBox.shrink();
    final episode = index + 1;
    final active =
        _road == widget.selectedRoad && episode == widget.selectedEpisode;
    final label = index < _currentRoad.identifier.length
        ? _currentRoad.identifier[index].trim()
        : '';
    return Semantics(
      selected: active,
      child: FilledButton(
        focusNode: _slots[slot],
        autofocus: _index == index,
        onPressed: () => widget.onEpisodeSelected(episode, _road),
        style: TvPlaybackStyle.button(selected: active),
        child: Text(
          label.isEmpty ? '第$episode集' : label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 17,
            height: 1.15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      onKeyEvent: _move,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: TvPlaybackStyle.text,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '选集  ·  共 $_count 集',
              style: const TextStyle(
                color: TvPlaybackStyle.secondary,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 16),
            if (_multiple)
              _selector(
                _route,
                _currentRoad.name.trim().isEmpty
                    ? '线路 ${_road + 1}'
                    : '线路 ${_road + 1} · ${_currentRoad.name}',
              ),
            if (_paged)
              _selector(
                _range,
                '第 ${_start + 1} – ${math.min(_start + _pageSize, _count)} 集',
              ),
            if (_count == 0)
              const Expanded(
                child: Center(
                  child: Text(
                    '这条线路暂无剧集',
                    style: TextStyle(color: TvPlaybackStyle.text),
                  ),
                ),
              )
            else
              Expanded(
                child: Column(
                  spacing: 10,
                  children: [
                    for (int row = 0; row < _rows; row++)
                      Expanded(
                        child: Row(
                          spacing: 10,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (int column = 0; column < _columns; column++)
                              Expanded(
                                child: _episode(row * _columns + column),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _multiple || _paged
                    ? '上方左右切换　　确定 播放　　返回 关闭'
                    : '方向键 选择　　确定 播放　　返回 关闭',
                style: const TextStyle(color: TvPlaybackStyle.secondary, fontSize: 15),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
