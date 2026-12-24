import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:flutter_modular/flutter_modular.dart';

import 'package:kazumi/bean/appbar/sys_app_bar.dart';
import 'package:kazumi/bean/dialog/dialog_helper.dart';
import 'package:kazumi/bean/widget/state_presentation.dart';
import 'package:kazumi/modules/bangumi/bangumi_item.dart';
import 'package:kazumi/modules/bangumi/sync_priority.dart';
import 'package:kazumi/modules/collect/collect_layout.dart';
import 'package:kazumi/modules/collect/collect_sync_plan.dart';
import 'package:kazumi/modules/collect/collect_type.dart';
import 'package:kazumi/pages/collect/collect_controller.dart';
import 'package:kazumi/pages/collect/collect_library_view.dart';
import 'package:kazumi/pages/collect/collect_sync_dialog.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:kazumi/bean/tv/tv_shelf.dart';
import 'package:kazumi/bean/tv/tv_style.dart';
import 'package:kazumi/utils/tv.dart';

class CollectPage extends StatefulWidget {
  const CollectPage({
    super.key,
    required this.controller,
  });

  final CollectController controller;

  @override
  State<CollectPage> createState() => _CollectPageState();
}

class _CollectPageState extends State<CollectPage> with KazumiDialogOwner {
  CollectController get collectController => widget.controller;
  bool get _syncDialogOpen => dialogs.isRunning;
  final Set<int> _pendingIds = {};
  late CollectLayout _layout;
  CollectType _tvFilter = CollectType.none;

  Future<bool> _syncStep(
    CollectSyncStep step, {
    required ValueChanged<String> onError,
    required void Function(String message, int current, int total) onProgress,
  }) =>
      switch (step) {
        CollectSyncStep.webDav => collectController.syncCollectibles(
            onError: onError,
          ),
        CollectSyncStep.bangumi => collectController.syncCollectiblesBangumi(
            onError: onError,
            onProgress: onProgress,
          ),
        CollectSyncStep.upload => collectController.uploadCollectiblesToWebDav(
            onError: onError,
          ),
      };

  @override
  void initState() {
    super.initState();
    // Read once; page switches never change the saved default.
    _layout = CollectLayout.fromValue(
      GStorage.getSetting(SettingsKeys.defaultCollectLayout),
    );
    collectController.loadCollectibles();
  }

  void _changeLayout(CollectLayout layout) {
    if (_layout == layout) return;
    setState(() => _layout = layout);
  }

  Future<void> _changeType(BangumiItem item, CollectType type) async {
    if (_syncDialogOpen || _pendingIds.contains(item.id)) return;
    setState(() => _pendingIds.add(item.id));
    try {
      await collectController.addCollect(item, type: type.value);
    } catch (_) {
      KazumiDialog.showToast(message: '修改收藏状态失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _pendingIds.remove(item.id));
    }
  }

  Future<void> _sync() async {
    if (_syncDialogOpen || _pendingIds.isNotEmpty) return;
    final plan = CollectSyncPlan(
      webDavEnabled: GStorage.getSetting(SettingsKeys.webDavEnable),
      webDavCollectiblesEnabled:
          GStorage.getSetting(SettingsKeys.webDavEnableCollect),
      bangumiEnabled: GStorage.getSetting(SettingsKeys.bangumiSyncEnable),
    );
    await dialogs.run((task) async {
      final destination = await task.show<CollectSyncDestination>(
        builder: (_) => CollectSyncDialog(
          plan: plan,
          priority: BangumiSyncPriority.fromValue(
            GStorage.getSetting(SettingsKeys.bangumiSyncPriority),
          ),
          onSync: _syncStep,
        ),
      );
      task.withContext((context) => context.pushNamed(switch (destination) {
            CollectSyncDestination.webDavSettings => '/settings/webdav/',
            CollectSyncDestination.bangumiSettings => '/settings/bangumi/',
          }));
    }, errorMessage: '同步未完成，请稍后重试');
  }

  @override
  Widget build(BuildContext context) {
    if (isTv) return Observer(builder: (_) {
      final entries = collectController.collectibles
          .where((entry) => !_tvFilter.isCollected || entry.type == _tvFilter.value)
          .toList()..sort((a, b) => b.time.compareTo(a.time));
      return TvShelf(
        section: _tvFilter,
        items: entries.map((entry) => entry.bangumiItem).toList(),
        showRating: GStorage.getSetting(SettingsKeys.showRating),
        onOpen: (item) => context.pushNamed('/info/', arguments: item),
        filters: [
          for (final type in const [CollectType.none, CollectType.watching,
              CollectType.planToWatch, CollectType.watched])
            TvFilter(
              selected: type == _tvFilter,
              label: type.isCollected ? type.label : '全部',
              onPressed: () => setState(() => _tvFilter = type),
            ),
        ],
        emptyTitle: '我的追番',
        empty: _TvEmptyCollection(filter: _tvFilter),
      );
    });
    return Scaffold(
      appBar: SysAppBar(
        needTopOffset: false,
        toolbarHeight: 72,
        title: Text(
          '追番',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Tooltip(
              message: '同步收藏',
              child: StateActionButton.tonal(
                text: '同步',
                onPressed: _syncDialogOpen || _pendingIds.isNotEmpty
                    ? null
                    : _sync,
                icon: Icons.sync_rounded,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Observer(
          builder: (context) {
            final showRating = GStorage.getSetting(SettingsKeys.showRating);
            final ratings = showRating
                ? collectController.ratingLabels
                : const <int, String?>{};
            return CollectLibraryView(
              entries: collectController.collectibles.toList(),
              ratingLabelOf: (item) => ratings[item.id],
              showRating: showRating,
              layout: _layout,
              onLayoutChanged: _changeLayout,
              canEdit: (item) =>
                  !_syncDialogOpen && !_pendingIds.contains(item.id),
              onOpen: (item) => context.pushNamed('/info/', arguments: item),
              onChangeType: (item, type) => unawaited(_changeType(item, type)),
            );
          },
        ),
      ),
    );
  }
}

class _TvEmptyCollection extends StatelessWidget {
  const _TvEmptyCollection({required this.filter});
  final CollectType filter;

  @override
  Widget build(BuildContext context) {
    final scale = TvStyle.scale(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.favorite_border_rounded,
            size: 44 * scale, color: TvStyle.accent),
        SizedBox(height: 12 * scale),
        Text(
          filter.isCollected ? '「${filter.label}」中还没有番剧' : '还没有追番',
          style: TextStyle(
            color: TvStyle.text,
            fontSize: 23 * scale,
            fontWeight: FontWeight.w700,
          ),
        ),
        SizedBox(height: 8 * scale),
        const Text('在番剧详情页选择「追番」，就可以在这里找到它'),
        SizedBox(height: 22 * scale),
        FilledButton.icon(
          onPressed: () => context.pushNamed('/search/'),
          style: FilledButton.styleFrom(
            minimumSize: Size(150 * scale, 46 * scale),
            backgroundColor: TvStyle.accent,
            foregroundColor: TvStyle.background,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            textStyle: TextStyle(fontSize: 17 * scale, fontWeight: FontWeight.w700),
          ),
          icon: const Icon(Icons.search_rounded),
          label: const Text('去找番'),
        ),
      ],
    );
  }
}
