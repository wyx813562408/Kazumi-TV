import 'package:flutter/material.dart';
import 'package:flutter_mobx/flutter_mobx.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/bean/dialog/dialog_helper.dart';
import 'package:kazumi/bean/tv/tv_style.dart';
import 'package:kazumi/pages/plugin_editor/plugin_update_actions.dart';
import 'package:kazumi/pages/plugin_editor/rule_dialogs.dart';
import 'package:kazumi/plugins/plugins_controller.dart';

typedef _Rule = ({String name, String version, PluginCatalogItemStatus status});

class TvRulesPage extends StatefulWidget {
  const TvRulesPage({super.key, required this.controller});
  final PluginsController controller;

  @override
  State<TvRulesPage> createState() => _TvRulesPageState();
}

class _TvRulesPageState extends State<TvRulesPage> {
  final _switchFocus = FocusNode();
  bool _installedOnly = false;
  bool _loading = false;
  bool _failed = false;
  String? _busy;

  PluginsController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    if (!controller.isPluginCatalogFresh) _load();
  }

  @override
  void dispose() {
    _switchFocus.dispose();
    super.dispose();
  }

  Future<void> _load({bool refresh = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      if (refresh) {
        await controller.refreshPluginCatalog();
      } else {
        await controller.ensurePluginCatalog();
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _activate(_Rule rule) async {
    if (_busy != null) return;
    if (!_installedOnly && rule.status == PluginCatalogItemStatus.installed) {
      setState(() => _installedOnly = true);
      _switchFocus.requestFocus();
      return;
    }
    final deleting = rule.status == PluginCatalogItemStatus.installed;
    if (deleting) {
      final confirmed = await confirmRuleDeletion(context, {rule.name});
      if (!mounted || !confirmed || _busy != null) return;
    }
    setState(() => _busy = rule.name);
    try {
      if (deleting) {
        await controller.removePlugins({rule.name});
        if (mounted && _installedOnly) _switchFocus.requestFocus();
      } else {
        await updatePluginWithFeedback(
          controller,
          rule.name,
          installing: rule.status == PluginCatalogItemStatus.install,
        );
      }
    } catch (_) {
      if (mounted) {
        KazumiDialog.showToast(context: context, message: '规则保存失败，请重试');
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scale = TvStyle.scale(context);
    return Scaffold(
      backgroundColor: TvStyle.background,
      body: SafeArea(
        minimum: EdgeInsets.symmetric(
          horizontal: TvStyle.inset(context),
          vertical: MediaQuery.sizeOf(context).height * .05,
        ),
        child: Observer(
          builder: (context) {
            // Locally installed rules remain manageable even if a repository is offline.
            final local = controller.pluginList.toList();
            final remote = controller.pluginHTTPList.toList()
              ..sort((a, b) => b.lastUpdate.compareTo(a.lastUpdate));
            final rules = <_Rule>[
              if (_installedOnly)
                for (final item in local)
                  (
                    name: item.name,
                    version: item.version,
                    status: PluginCatalogItemStatus.installed,
                  )
              else
                for (final item in remote)
                  (
                    name: item.name,
                    version: item.version,
                    status: controller.pluginStatus(item),
                  ),
            ];
            return Column(
              children: [
                Row(
                  spacing: 10 * scale,
                  children: [
                    IconButton(
                      tooltip: '返回',
                      color: TvStyle.text,
                      onPressed: () => context.maybePop(),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    Expanded(
                      child: Text(
                        _installedOnly ? '已安装规则' : '规则管理',
                        style: TextStyle(
                          color: TvStyle.text,
                          fontWeight: FontWeight.w700,
                          fontSize: 26 * scale,
                        ),
                      ),
                    ),
                    TextButton(
                      focusNode: _switchFocus,
                      style: TextButton.styleFrom(
                        foregroundColor: TvStyle.lilac,
                        textStyle: TextStyle(fontSize: 18 * scale),
                      ),
                      onPressed: () =>
                          setState(() => _installedOnly = !_installedOnly),
                      child: Text(
                        _installedOnly ? '规则仓库' : '已安装 ${local.length}',
                      ),
                    ),
                    if (!_installedOnly)
                      IconButton(
                        tooltip: '刷新规则列表',
                        color: TvStyle.text,
                        onPressed: _loading ? null : () => _load(refresh: true),
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                  ],
                ),
                SizedBox(height: 16 * scale),
                if (!_installedOnly && _failed && rules.isNotEmpty)
                  const Text(
                    '刷新失败，正在显示上次获取的规则。',
                    style: TextStyle(color: TvStyle.muted),
                  ),
                Expanded(
                  child: rules.isEmpty
                      ? _empty()
                      : GridView.builder(
                          key: ValueKey(_installedOnly),
                          padding: const EdgeInsets.all(5),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisExtent: 92 * scale,
                                mainAxisSpacing: 14 * scale,
                                crossAxisSpacing: 18 * scale,
                              ),
                          itemCount: rules.length,
                          itemBuilder: (context, index) =>
                              _card(rules[index], index == 0, scale),
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _empty() {
    if (_installedOnly) {
      return const Center(
        child: Text(
          '还没有安装规则',
          style: TextStyle(fontSize: 20, color: TvStyle.muted),
        ),
      );
    }
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Center(
      child: FilledButton.tonalIcon(
        autofocus: true,
        onPressed: () => _load(refresh: true),
        icon: const Icon(Icons.refresh_rounded),
        label: Text(_failed ? '无法访问规则仓库，重试' : '暂无规则，重新加载'),
      ),
    );
  }

  Widget _card(_Rule rule, bool first, double scale) {
    final (label, icon) = switch (rule.status) {
      PluginCatalogItemStatus.install => ('安装', Icons.add_rounded),
      PluginCatalogItemStatus.update => ('更新', Icons.sync_rounded),
      PluginCatalogItemStatus.installed =>
        _installedOnly
            ? ('删除', Icons.delete_outline_rounded)
            : ('已安装', Icons.check_rounded),
    };
    final color = rule.status == PluginCatalogItemStatus.installed
        ? TvStyle.lilac
        : TvStyle.accent;
    return Material(
      key: ValueKey(rule.name),
      color: TvStyle.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        autofocus: first,
        focusColor: TvStyle.accent.withValues(alpha: .14),
        onTap: () => _activate(rule),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 22 * scale),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      rule.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 21 * scale,
                        color: TvStyle.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      rule.version,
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
              if (_busy == rule.name)
                const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else ...[
                Icon(icon, size: 23 * scale, color: color),
                SizedBox(width: 5 * scale),
                Text(
                  label,
                  style: TextStyle(fontSize: 17 * scale, color: color),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
