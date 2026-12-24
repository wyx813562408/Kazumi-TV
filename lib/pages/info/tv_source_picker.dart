part of 'source_sheet.dart';

class TvSourcePicker extends StatefulWidget {
  const TvSourcePicker({
    super.key,
    required this.keyword,
    required this.groups,
    required this.firstResultSource,
    required this.onSourceSearch,
    required this.onRetry,
    required this.onVerify,
    required this.onPlay,
    required this.onClose,
  });

  final String keyword;
  final List<SourceSearchGroup> groups;
  final String? firstResultSource;
  final ValueChanged<String> onSourceSearch;
  final ValueChanged<String> onRetry;
  final ValueChanged<String> onVerify;
  final void Function(String name, SearchItem result) onPlay;
  final VoidCallback onClose;

  @override
  State<TvSourcePicker> createState() => _TvSourcePickerState();
}

typedef _TvChoice = ({IconData icon, String title, VoidCallback select});

class _TvSourcePickerState extends State<TvSourcePicker> {
  // Stable positions keep focus attached while pending results are replaced.
  final _sources = <int, FocusNode>{};
  final _choices = <int, FocusNode>{};
  final _lastChoice = <String, int>{};
  String? _selected;

  @override
  void dispose() {
    for (final node in [..._sources.values, ..._choices.values]) {
      node.dispose();
    }
    super.dispose();
  }

  int get _index {
    final name = _selected ?? widget.firstResultSource;
    final index = widget.groups.indexWhere((group) => group.name == name);
    return index < 0 ? 0 : index;
  }

  void _focus(FocusNode? node) {
    if (node == null || node.parent == null || node.context?.mounted != true) {
      return;
    }
    FocusTraversalPolicy.defaultTraversalRequestFocusCallback(node);
  }

  @override
  void didUpdateWidget(TvSourcePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.groups.isEmpty) return;
    final firstResponse =
        _selected == null &&
        oldWidget.firstResultSource == null &&
        widget.firstResultSource != null;
    final inResults = _choices.values.any((node) => node.hasFocus);
    if (!firstResponse && !inResults) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          widget.groups.isEmpty ||
          ModalRoute.isCurrentOf(context) != true) {
        return;
      }
      if (firstResponse && _selected == null) {
        _focus(_sources[_index]);
      } else if (inResults && FocusScope.of(context).focusedChild == null) {
        _focus(_choices[0]);
      }
    });
  }

  void _select(String name) {
    if (_selected != name) setState(() => _selected = name);
  }

  List<_TvChoice> _actions(SourceSearchGroup group) {
    final name = group.name;
    return [
      if (group.hasResults)
        for (final result in group.results)
          (
            icon: Icons.play_circle_rounded,
            title: result.name,
            select: () => widget.onPlay(name, result),
          ),
      if (group.status == PluginSearchStatus.captcha)
        (
          icon: Icons.verified_user_rounded,
          title: '进行验证',
          select: () => widget.onVerify(name),
        ),
      if (!group.hasResults && !group.isSearching)
        (
          icon: Icons.refresh_rounded,
          title: '重新检索',
          select: () => widget.onRetry(name),
        ),
      (
        icon: Icons.edit_rounded,
        title: '修改检索词',
        select: () => widget.onSourceSearch(name),
      ),
    ];
  }

  Widget _column({
    required List<_TvChoice> entries,
    required bool sources,
    required int current,
    required VoidCallback switchPane,
  }) {
    final nodes = sources ? _sources : _choices;
    final scale = TvStyle.scale(context);
    return SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.all(6),
      child: Column(
        children: [
          for (final (index, entry) in entries.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                      _focus(nodes[index - 1]),
                  const SingleActivator(LogicalKeyboardKey.arrowDown): () {
                    if (index + 1 < entries.length) _focus(nodes[index + 1]);
                  },
                  const SingleActivator(LogicalKeyboardKey.arrowLeft): () {
                    if (!sources) switchPane();
                  },
                  const SingleActivator(LogicalKeyboardKey.arrowRight): () {
                    if (sources) switchPane();
                  },
                },
                child: _row(
                  entry: entry,
                  source: sources ? widget.groups[index] : null,
                  active: sources && current == index,
                  node: nodes.putIfAbsent(index, FocusNode.new),
                  scale: scale,
                  onFocus: (focused) {
                    if (!focused || !mounted || widget.groups.isEmpty) return;
                    if (sources && index != _index) {
                      _select(entry.title);
                    } else if (!sources) {
                      _lastChoice[widget.groups[_index].name] = index;
                    }
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row({
    required _TvChoice entry,
    required SourceSearchGroup? source,
    required bool active,
    required FocusNode node,
    required double scale,
    required ValueChanged<bool> onFocus,
  }) {
    final playable = entry.icon == Icons.play_circle_rounded;
    final selectedColor = Color.alphaBlend(
      TvStyle.accent.withValues(alpha: .17),
      TvStyle.surface,
    );
    return Material(
      color: active
          ? selectedColor
          : playable
          ? TvStyle.panel
          : TvStyle.surface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        focusNode: node,
        autofocus: active,
        selected: active,
        focusColor: TvStyle.accent.withValues(alpha: .15),
        onFocusChange: onFocus,
        onTap: entry.select,
        minTileHeight: 62 * scale,
        contentPadding: EdgeInsets.symmetric(horizontal: 16 * scale),
        title: Text(
          entry.title,
          maxLines: source == null ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 18 * scale,
            fontWeight: FontWeight.w600,
            color: active ? TvStyle.accent : TvStyle.text,
          ),
        ),
        subtitle: source == null
            ? null
            : Text(
                source.statusLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14 * scale,
                  color: source.hasResults ? TvStyle.accent : TvStyle.muted,
                ),
              ),
        leading: source == null
            ? Icon(
                entry.icon,
                size: (playable ? 28 : 23) * scale,
                color: playable ? TvStyle.accent : TvStyle.muted,
              )
            : null,
        trailing: source == null
            ? null
            : Icon(
                entry.icon,
                size: 24 * scale,
                color: active ? TvStyle.accent : TvStyle.muted,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (widget.groups.isEmpty) {
      return Scaffold(
        body: Center(
          child: FilledButton(
            autofocus: true,
            onPressed: widget.onClose,
            child: const Text('暂无播放来源，返回详情'),
          ),
        ),
      );
    }
    final index = _index;
    final group = widget.groups[index];
    final actions = _actions(group);
    void enterResults() {
      _select(group.name);
      final row = (_lastChoice[group.name] ?? 0).clamp(0, actions.length - 1);
      _focus(_choices[row]);
    }

    final scale = TvStyle.scale(context);
    final available = widget.groups.where((g) => g.hasResults).length;
    Widget heading(String title, String status) => Padding(
      padding: EdgeInsets.fromLTRB(6, 0, 6, 10 * scale),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 17 * scale,
                fontWeight: FontWeight.w600,
                color: TvStyle.text,
              ),
            ),
          ),
          SizedBox(width: 8 * scale),
          Text(
            status,
            style: TextStyle(fontSize: 15 * scale, color: TvStyle.muted),
          ),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: TvStyle.background,
      body: DecoratedBox(
        decoration: TvStyle.backdrop,
        child: SafeArea(
          minimum: EdgeInsets.symmetric(
            horizontal: TvStyle.inset(context),
            vertical: size.height * .064,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Semantics(
                  header: true,
                  child: Text(
                    widget.keyword,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 30 * scale,
                      height: 1.22,
                      fontWeight: FontWeight.w800,
                      color: TvStyle.text,
                    ),
                  ),
                ),
              ),
              SizedBox(height: 30 * scale),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: Column(
                        children: [
                          heading(
                            '播放来源',
                            '$available / ${widget.groups.length} 可用',
                          ),
                          Expanded(
                            child: _column(
                              sources: true,
                              current: index,
                              switchPane: enterResults,
                              entries: [
                                for (final source in widget.groups)
                                  (
                                    icon: Icons.chevron_right_rounded,
                                    title: source.name,
                                    select: () {
                                      if (source == group) {
                                        enterResults();
                                      } else {
                                        _select(source.name);
                                      }
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: size.width * .035),
                    Expanded(
                      flex: 6,
                      child: Column(
                        children: [
                          heading(
                            group.keyword == widget.keyword
                                ? '匹配结果'
                                : '检索「${group.keyword}」',
                            group.statusLabel,
                          ),
                          Expanded(
                            child: KeyedSubtree(
                              key: ValueKey(group.name),
                              child: _column(
                                entries: actions,
                                sources: false,
                                current: index,
                                switchPane: () => _focus(_sources[index]),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
