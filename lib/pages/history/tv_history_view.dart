import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/bean/card/network_img_layer.dart';
import 'package:kazumi/bean/dialog/dialog_helper.dart';
import 'package:kazumi/bean/tv/tv_style.dart';
import 'package:kazumi/modules/history/history_module.dart';
import 'package:kazumi/pages/history/history_list_query.dart';

class TvHistoryView extends StatefulWidget {
  const TvHistoryView({
    super.key,
    required this.entries,
    required this.editing,
    required this.onToggleEditing,
    required this.onClear,
    required this.itemBuilder,
  });

  final List<History> entries;
  final bool editing;
  final VoidCallback? onToggleEditing;
  final VoidCallback? onClear;
  final Widget Function(History history, bool first) itemBuilder;

  @override
  State<TvHistoryView> createState() => _TvHistoryViewState();
}

class _TvHistoryViewState extends State<TvHistoryView> {
  HistorySourceFilter _source = HistorySourceFilter.all;
  String _query = '';
  final _searchButton = FocusNode();

  @override
  void dispose() {
    _searchButton.dispose();
    super.dispose();
  }

  void _clearSearch({bool resetSource = false}) {
    setState(() {
      _query = '';
      if (resetSource) _source = HistorySourceFilter.all;
    });
    if (!widget.editing && widget.entries.isNotEmpty) {
      _searchButton.requestFocus();
    }
  }

  Future<void> _search() async {
    var query = _query;
    final value = await KazumiDialog.show<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: TvStyle.panel,
        title: const Text('搜索历史记录'),
        content: SizedBox(
          width: 420,
          child: TextFormField(
            autofocus: true,
            initialValue: query,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(labelText: '番剧、别名或来源'),
            onChanged: (text) => query = text,
            onFieldSubmitted: (text) => Navigator.pop(context, text),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, query),
            child: const Text('搜索'),
          ),
        ],
      ),
    );
    if (mounted && value != null) setState(() => _query = value.trim());
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final scale = TvStyle.scale(context);
    final entries = groupHistoryEntries(
      widget.entries,
      query: _query,
      source: _source,
    ).expand((group) => group.entries).toList();
    final indices = {
      for (var i = 0; i < entries.length; i++) ValueKey(entries[i].key): i,
    };
    final filtered = _query.isNotEmpty || _source != HistorySourceFilter.all;
    // Two identical filters add extra remote stops on a fresh TV install.
    final showSources =
        _source != HistorySourceFilter.all ||
        widget.entries.any(
          (entry) => entry.entryKind == HistoryEntryKind.offline,
        );
    return Scaffold(
      backgroundColor: TvStyle.background,
      resizeToAvoidBottomInset: false,
      body: DecoratedBox(
        decoration: TvStyle.backdrop,
        child: SafeArea(
          minimum: EdgeInsets.symmetric(
            horizontal: TvStyle.inset(context),
            vertical: screen.height * .05,
          ),
          child: Column(
            children: [
              Row(
                spacing: 8 * scale,
                children: [
                  IconButton(
                    tooltip: '返回',
                    autofocus: widget.entries.isEmpty && !filtered,
                    color: TvStyle.text,
                    onPressed: () => context.maybePop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  Expanded(
                    child: FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: Row(
                        children: [
                          Text(
                            '历史记录',
                            style: TextStyle(
                              fontSize: 26 * scale,
                              color: TvStyle.text,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (!filtered && entries.isNotEmpty)
                            Padding(
                              padding: EdgeInsets.only(left: 12 * scale),
                              child: Text(
                                '${entries.length} 条',
                                style: TextStyle(
                                  color: TvStyle.muted,
                                  fontSize: 16 * scale,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (widget.entries.isNotEmpty || filtered) ...[
                    if (showSources)
                      for (final source in const [
                        HistorySourceFilter.all,
                        HistorySourceFilter.online,
                      ])
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: source == _source
                                ? TvStyle.accent
                                : TvStyle.text,
                            backgroundColor: source == _source
                                ? TvStyle.surface
                                : null,
                            textStyle: TextStyle(fontSize: 17 * scale),
                          ),
                          onPressed: () => setState(() => _source = source),
                          child: Text(source.label),
                        ),
                    if (!widget.editing)
                      TextButton.icon(
                        focusNode: _searchButton,
                        style: TextButton.styleFrom(
                          foregroundColor: TvStyle.text,
                          backgroundColor: TvStyle.panel,
                          textStyle: TextStyle(fontSize: 17 * scale),
                        ),
                        onPressed: _search,
                        icon: const Icon(Icons.search_rounded),
                        label: const Text('搜索'),
                      ),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: widget.editing
                            ? TvStyle.background
                            : TvStyle.text,
                        backgroundColor: widget.editing
                            ? TvStyle.accent
                            : TvStyle.panel,
                        textStyle: TextStyle(fontSize: 17 * scale),
                      ),
                      onPressed: widget.onToggleEditing,
                      child: Text(widget.editing ? '完成' : '管理'),
                    ),
                    if (widget.editing)
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error,
                        ),
                        onPressed: widget.onClear,
                        child: const Text('清空全部'),
                      ),
                  ],
                ],
              ),
              if (_query.isNotEmpty)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '“$_query” · ${entries.length} 条记录',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: TvStyle.muted,
                          fontSize: 17 * scale,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: TvStyle.accent,
                      ),
                      onPressed: _clearSearch,
                      icon: const Icon(Icons.close_rounded),
                      label: const Text('清除搜索'),
                    ),
                  ],
                ),
              SizedBox(height: 18 * scale),
              Expanded(
                child: entries.isEmpty
                    ? _emptyState(filtered)
                    : ListView.builder(
                        key: ValueKey((_query, _source)),
                        padding: const EdgeInsets.all(6),
                        itemCount: entries.length,
                        findChildIndexCallback: (key) => indices[key],
                        itemBuilder: (context, index) => Padding(
                          key: ValueKey(entries[index].key),
                          padding: EdgeInsets.only(bottom: 12 * scale),
                          child: widget.itemBuilder(entries[index], index == 0),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyState(bool filtered) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 18,
        children: [
          Icon(
            filtered ? Icons.search_off_rounded : Icons.history_rounded,
            color: TvStyle.muted,
            size: 64,
          ),
          Text(
            filtered ? '没有找到相关记录' : '还没有观看记录',
            style: const TextStyle(fontSize: 22, color: TvStyle.text),
          ),
          if (filtered)
            FilledButton.tonal(
              autofocus: true,
              onPressed: () => _clearSearch(resetSource: true),
              child: const Text('查看全部记录'),
            ),
        ],
      ),
    );
  }
}

class TvHistoryTile extends StatelessWidget {
  const TvHistoryTile({
    super.key,
    required this.title,
    required this.episode,
    required this.position,
    required this.poster,
    required this.metadata,
    required this.autofocus,
    required this.onOpen,
    required this.detailsOnly,
    required this.actions,
  });

  final String title;
  final String episode;
  final String position;
  final String poster;
  final String metadata;
  final bool autofocus;
  final VoidCallback? onOpen;
  final bool detailsOnly;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final scale = TvStyle.scale(context);
    final action = detailsOnly
        ? '查看详情'
        : position.isEmpty
        ? '播放'
        : '继续播放';
    return Material(
      color: TvStyle.panel,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: onOpen != null,
              child: InkWell(
                autofocus: autofocus && onOpen != null,
                onTap: onOpen,
                focusColor: TvStyle.accent.withValues(alpha: .15),
                child: Padding(
                  padding: EdgeInsets.all(12 * scale),
                  child: Row(
                    spacing: 18 * scale,
                    children: [
                      ExcludeSemantics(
                        child: SizedBox(
                          width: 74 * scale,
                          height: 106 * scale,
                          child: poster.isEmpty
                              ? Icon(
                                  Icons.movie_outlined,
                                  size: 32 * scale,
                                  color: TvStyle.lilac,
                                )
                              : NetworkImgLayer(
                                  src: poster,
                                  width: 74 * scale,
                                  height: 106 * scale,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 6 * scale,
                          children: [
                            Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 21 * scale,
                                height: 1.25,
                                color: TvStyle.text,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Row(
                              spacing: 16 * scale,
                              children: [
                                Flexible(
                                  child: Text(
                                    episode,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 17 * scale,
                                      color: TvStyle.text,
                                    ),
                                  ),
                                ),
                                if (position.isNotEmpty)
                                  Text(
                                    position,
                                    style: TextStyle(
                                      fontSize: 17 * scale,
                                      color: TvStyle.accent,
                                    ),
                                  ),
                              ],
                            ),
                            Text(
                              metadata,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15 * scale,
                                color: TvStyle.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (onOpen != null)
                        Builder(
                          builder: (context) {
                            final focused = Focus.of(context).hasFocus;
                            return DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(32 * scale),
                                color: focused
                                    ? TvStyle.accent
                                    : Colors.transparent,
                              ),
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 14 * scale,
                                  vertical: 8 * scale,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      detailsOnly
                                          ? Icons.info_outline_rounded
                                          : Icons.play_arrow_rounded,
                                      color: focused
                                          ? TvStyle.background
                                          : TvStyle.muted,
                                      size: 24 * scale,
                                    ),
                                    SizedBox(width: 4 * scale),
                                    Text(
                                      action,
                                      style: TextStyle(
                                        fontSize: 16 * scale,
                                        fontWeight: FontWeight.w600,
                                        color: focused
                                            ? TvStyle.background
                                            : TvStyle.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 12 * scale),
            child: actions,
          ),
        ],
      ),
    );
  }
}
