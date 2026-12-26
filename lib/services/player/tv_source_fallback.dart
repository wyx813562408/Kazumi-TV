import 'dart:async';

import 'package:kazumi/modules/roads/road_module.dart';
import 'package:kazumi/modules/search/plugin_search_module.dart';
import 'package:kazumi/plugins/plugins.dart';
import 'package:kazumi/services/player/tv_episode_match.dart';
import 'package:kazumi/services/plugin/rule_engine_models.dart'
    show RuleCancelToken;
import 'package:kazumi/utils/episode_url.dart';

typedef TvSourceLookup = Future<List<TvSourceOption>> Function(RuleCancelToken);

/// Sampled once a second. A growing buffer is progress even before the video
/// moves. Pausing, seeking, opening the picker and backgrounding reset it.
class TvStallWatch {
  Duration? _position;
  Duration? _buffer;
  int _seconds = 0;

  bool tick({
    required Duration position,
    required Duration buffer,
    required bool waiting,
  }) {
    if (!waiting || position != _position || buffer != _buffer) {
      _seconds = 0;
    } else {
      _seconds++;
    }
    _position = position;
    _buffer = buffer;
    return _seconds >= 18;
  }
}

class TvSourceOption {
  const TvSourceOption(this.plugin, this.title, this.src);
  final Plugin plugin;
  final String title;
  final String src;

  static List<TvSourceOption> fromResults(
    Iterable<Plugin> plugins,
    Iterable<PluginSearchResponse> responses,
  ) => [
    for (final plugin in plugins)
      for (final response in responses)
        if (response.pluginName == plugin.name)
          for (final result in response.data)
            TvSourceOption(plugin, result.name, result.src),
  ];
}

typedef TvPlaybackTarget = ({
  TvSourceOption source,
  List<Road> roads,
  int road,
  int episode,
});

/// One finite queue per explicit selection. No background WebViews or media
/// requests: only the next matching source's chapter list is fetched.
class TvSourceFallback {
  TvSourceFallback({
    required TvSourceOption current,
    required List<Road> roads,
    required int road,
    required int episode,
    required TvSourceLookup alternatives,
    this.confirmHistoryTitle = false,
  }) : _lookup = alternatives,
       _current = current {
    final selected = roads.elementAtOrNull(road);
    _label = selected?.identifier.elementAtOrNull(episode - 1) ?? '';
    final page = selected?.data.elementAtOrNull(episode - 1);
    if (page != null) _pages.add(_key(current, page));
    _addRoads(current, roads, skip: road);
  }

  final TvSourceLookup _lookup;
  final bool confirmHistoryTitle;
  final TvSourceOption _current;
  late final String _label;
  final _pages = <String>{};
  final _ready = <TvPlaybackTarget>[];
  final _deferred = <TvPlaybackTarget>[];
  final _token = RuleCancelToken();
  Iterator<TvSourceOption>? _sources;
  int _attempts = 0;
  int _lookups = 0;

  void cancel() => _token.cancel();

  String _key(TvSourceOption source, String page) =>
      episodeUrlKey(normalizeEpisodeUrl(source.plugin.baseUrl, page));

  void _addRoads(TvSourceOption source, List<Road> roads, {int? skip}) {
    for (var i = 0; i < roads.length; i++) {
      if (i == skip) continue;
      final episode = tvMatchingEpisode(_label, roads[i]);
      if (episode == null) continue;
      if (!_pages.add(_key(source, roads[i].data[episode - 1]))) continue;
      // Give another provider a chance before spending the entire budget
      // on several mirrors of one broken embedded player.
      final queue = _ready.isEmpty ? _ready : _deferred;
      queue.add((source: source, roads: roads, road: i, episode: episode));
    }
  }

  Future<TvPlaybackTarget?> next() async {
    if (_token.isCancelled || _attempts >= 5 || _label.isEmpty) return null;
    if (_ready.isEmpty && _sources == null) {
      final seen = {_current.plugin.name};
      try {
        final options = await _lookup(_token);
        // History stores the Bangumi name, which can differ from the
        // selected season. Require the original catalog entry in that case.
        final title = confirmHistoryTitle
            ? options
                  .where(
                    (o) =>
                        o.plugin.name == _current.plugin.name &&
                        o.src == _current.src,
                  )
                  .firstOrNull
                  ?.title
            : _current.title;
        if (title == null || _token.isCancelled) return null;
        _sources = options
            .where(
              (option) =>
                  option.src.trim().isNotEmpty &&
                  tvSameShow(title, option.title) &&
                  seen.add(option.plugin.name),
            )
            .iterator;
      } catch (_) {
        return null;
      }
    }
    while (_ready.isEmpty && !_token.isCancelled) {
      if (_lookups >= 8 || !_sources!.moveNext()) {
        if (_deferred.isNotEmpty) _ready.add(_deferred.removeAt(0));
        break;
      }
      final source = _sources!.current;
      _lookups++;
      final token = RuleCancelToken();
      unawaited(_token.whenCancel.then((_) => token.cancel()));
      try {
        final roads = await source.plugin
            .queryChapterRoads(source.src, cancelToken: token)
            .timeout(
              const Duration(seconds: 4),
              onTimeout: () {
                token.cancel();
                return <Road>[];
              },
            );
        if (_token.isCancelled) return null;
        _addRoads(source, roads);
      } catch (_) {
        // A missing list, network error or verification prompt is local
        // to this source. Do not open interactive dialogs mid-playback.
        continue;
      }
    }
    if (_token.isCancelled || _ready.isEmpty) return null;
    _attempts++;
    return _ready.removeAt(0);
  }
}
