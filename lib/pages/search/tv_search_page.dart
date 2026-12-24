part of 'search_page.dart';

// Keep the submitted query canonical for retries, pagination and history.
// The search bar only shows friendly names for remote-selected shortcuts.
String _tvQueryLabel(String query) {
  if (query == 'score:8..') return '8 分以上';
  if (query == 'sort:rank rank:1..100') return '口碑前 100';
  final season = RegExp(r'^season:(\d{4})Q([1-4])$').firstMatch(query);
  if (season != null) {
    final month = (int.parse(season[2]!) - 1) * 3 + 1;
    return '${season[1]} 年 $month 月新番';
  }
  return _readableQuery(query);
}

extension _TvSearchPage on _SearchPageState {
  void _enterContent() {
    final target = _tvFirstItem.context;
    if (target != null && target.mounted && _tvFirstItem.parent != null) {
      _tvFirstItem.requestFocus();
      Scrollable.ensureVisible(
        target,
        alignment: .5,
        duration: TvStyle.motion(context, 120),
      );
    } else {
      final origin = FocusManager.instance.primaryFocus;
      if (_scroll.hasClients) _scroll.jumpTo(0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            origin == FocusManager.instance.primaryFocus &&
            _tvFirstItem.parent != null &&
            _tvFirstItem.context?.mounted == true) {
          _tvFirstItem.requestFocus();
        }
      });
    }
  }

  void _tvSubmitInput(String value) {
    if (value.trim().isEmpty) {
      _inputFocus.requestFocus();
      return;
    }
    final previous = _submittedQuery;
    if (_tvOrigin != null &&
        previous != null &&
        value == _tvQueryLabel(previous)) {
      _submit(previous);
      return;
    }
    _tvOrigin = null;
    _submit(value);
  }

  Widget _tvSearchPage() {
    final scale = TvStyle.scale(context);
    final radius = BorderRadius.circular(12 * scale);
    return PopScope(
      canPop: !_hasSearched || widget.initialQuery.isNotEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _hasSearched) _tvBackToDiscovery();
      },
      child: Scaffold(
        backgroundColor: TvStyle.background,
        resizeToAvoidBottomInset: false,
        body: DecoratedBox(
          decoration: TvStyle.backdrop,
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: TvStyle.inset(context),
                vertical: MediaQuery.sizeOf(context).height * .05,
              ),
              child: Column(
                children: [
                  CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.arrowDown):
                          _enterContent,
                    },
                    child: Row(
                      spacing: 14 * scale,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _input,
                            focusNode: _inputFocus,
                            textInputAction: TextInputAction.search,
                            onSubmitted: _tvSubmitInput,
                            cursorColor: TvStyle.accent,
                            style: TextStyle(
                              fontSize: 19 * scale,
                              color: TvStyle.text,
                            ),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: TvStyle.surface,
                              hintText: '输入番剧名称',
                              hintStyle: const TextStyle(color: TvStyle.muted),
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                size: 25 * scale,
                                color: TvStyle.accent,
                              ),
                              prefixIconConstraints: BoxConstraints(
                                minWidth: 56 * scale,
                              ),
                              contentPadding: EdgeInsets.symmetric(
                                vertical: 14 * scale,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: radius,
                                borderSide: BorderSide.none,
                              ),
                              suffixIcon:
                                  ValueListenableBuilder<TextEditingValue>(
                                    valueListenable: _input,
                                    builder: (_, value, _) =>
                                        value.text.isEmpty && !_hasSearched
                                        ? const SizedBox.shrink()
                                        : IconButton(
                                            tooltip: '清空搜索',
                                            onPressed: _clearSearch,
                                            icon: const Icon(
                                              Icons.close_rounded,
                                              color: TvStyle.text,
                                            ),
                                          ),
                                  ),
                            ),
                          ),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: Size(
                              112 * scale,
                              math.max(48, 54 * scale),
                            ),
                            backgroundColor: TvStyle.accent,
                            foregroundColor: TvStyle.background,
                            shape: RoundedRectangleBorder(borderRadius: radius),
                          ),
                          onPressed: () => _tvSubmitInput(_input.text),
                          child: Text(
                            '搜索',
                            style: TextStyle(
                              fontSize: 18 * scale,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 18 * scale),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) => Observer(
                        builder: (_) => CustomScrollView(
                          controller: _scroll,
                          slivers: _hasSearched
                              ? _resultSlivers(constraints.maxWidth)
                              : [
                                  SliverToBoxAdapter(
                                    child: _tvDiscovery(scale),
                                  ),
                                ],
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

  List<Widget> _tvResultSlivers(
    double width,
    List<BangumiItem> items,
    bool busy,
  ) {
    if (items.isEmpty) {
      // A completed empty search also sets isTimeOut, but exhausts the pages.
      final retry = _controller.isTimeOut && _controller.hasMoreSearchResults;
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: busy
                ? const CircularProgressIndicator()
                : FilledButton.tonalIcon(
                    focusNode: _tvFirstItem,
                    autofocus: true,
                    onPressed: retry
                        ? () => _submit(_submittedQuery!)
                        : _inputFocus.requestFocus,
                    icon: Icon(retry ? Icons.refresh : Icons.search_rounded),
                    label: Text(retry ? '搜索失败，按确定重试' : '没有找到番剧，换个关键词'),
                  ),
          ),
        ),
      ];
    }
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text(
            '搜索结果  ·  ${items.length} 部',
            style: const TextStyle(fontSize: 19, color: TvStyle.lilac),
          ),
        ),
      ),
      _SearchResultGrid(
        items: items,
        width: width,
        showRating: GStorage.getSetting(SettingsKeys.showRating),
        firstFocus: _tvFirstItem,
        onReturnToSearch: _inputFocus.requestFocus,
      ),
      if (busy) const SliverToBoxAdapter(child: LinearProgressIndicator()),
    ];
  }

  Widget _tvDiscovery(double scale) {
    final histories = _controller.searchHistories
        .map((entry) => entry.keyword)
        .toSet()
        .take(10);
    final now = DateTime.now();
    final season = '${now.year}Q${1 + (now.month - 1) ~/ 3}';
    final gap = 12 * scale;

    Widget choice(String key, String label, String query, {IconData? icon}) {
      final primary = icon != null;
      return FilledButton(
        focusNode: (_tvOrigin ?? 'season') == key ? _tvFirstItem : null,
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? TvStyle.accent
                : primary
                ? TvStyle.panel
                : TvStyle.surface,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.focused)
                ? TvStyle.background
                : TvStyle.text,
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12 * scale),
            ),
          ),
          padding: WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 12 * scale),
          ),
          minimumSize: WidgetStatePropertyAll(
            Size(0, math.max(48, (primary ? 58 : 41) * scale)),
          ),
          textStyle: WidgetStatePropertyAll(
            TextStyle(
              fontSize: (primary ? 18 : 16) * scale,
              fontWeight: primary ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
        onPressed: () {
          _tvOrigin = key;
          _submit(query);
        },
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (primary) ...[
              Icon(icon, size: 22 * scale),
              SizedBox(width: gap),
            ],
            Flexible(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      );
    }

    Widget heading(String title, {Widget? trailing}) => Padding(
      padding: EdgeInsets.only(top: 16 * scale, bottom: 10 * scale),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 19 * scale,
                fontWeight: FontWeight.w700,
                color: TvStyle.text,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );

    // Consistent column widths keep vertical D-pad movement predictable,
    // even when the recent searches contain very long titles.
    Widget grid(List<Widget> cells) => LayoutBuilder(
      builder: (_, constraints) {
        final width = (constraints.maxWidth - gap * 4) / 5;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final cell in cells) SizedBox(width: width, child: cell),
          ],
        );
      },
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: 6 * scale),
        CallbackShortcuts(
          bindings: {
            const SingleActivator(
              LogicalKeyboardKey.arrowUp,
              includeRepeats: false,
            ): _inputFocus.requestFocus,
          },
          child: Row(
            spacing: gap,
            children: [
              Expanded(
                child: choice(
                  'season',
                  '本季新番',
                  'season:$season',
                  icon: Icons.calendar_month_outlined,
                ),
              ),
              Expanded(
                child: choice(
                  'rating',
                  '8 分以上',
                  'score:8..',
                  icon: Icons.star_outline_rounded,
                ),
              ),
              Expanded(
                child: choice(
                  'rank',
                  '口碑前 100',
                  'sort:rank rank:1..100',
                  icon: Icons.emoji_events_outlined,
                ),
              ),
            ],
          ),
        ),
        if (histories.isNotEmpty) ...[
          heading(
            '最近搜索',
            trailing: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: TvStyle.muted,
                textStyle: TextStyle(fontSize: 15 * scale),
              ),
              onPressed: _confirmClearHistory,
              icon: Icon(Icons.delete_outline_rounded, size: 18 * scale),
              label: const Text('清空记录'),
            ),
          ),
          grid([
            for (final query in histories)
              choice('history-$query', _tvQueryLabel(query), query),
          ]),
        ],
        heading('热门题材'),
        grid([
          for (final tag in defaultAnimeTags)
            choice(
              'tag-$tag',
              tag,
              SearchParser.fromFilterState(SearchFilterState(tags: [tag])),
            ),
        ]),
        SizedBox(height: gap),
      ],
    );
  }

  Future<void> _confirmClearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清空搜索记录？'),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('清空记录'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      _tvOrigin = null;
      await _controller.clearSearchHistory();
      if (mounted) _inputFocus.requestFocus();
    }
  }
}
