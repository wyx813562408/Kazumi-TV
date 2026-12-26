import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:kazumi/bean/tv/tv_style.dart';
import 'package:kazumi/request/config/api_endpoints.dart';
import 'package:kazumi/services/network/acceleration_mode.dart';
import 'package:kazumi/services/network/bangumi_acceleration.dart';
import 'package:kazumi/services/network/image_acceleration.dart';
import 'package:kazumi/services/network/rules_mirror.dart';
import 'package:kazumi/services/storage/storage.dart';

class TvSettingsPage extends StatefulWidget {
  const TvSettingsPage({super.key, this.networkFirst = false});

  final bool networkFirst;

  @override
  State<TvSettingsPage> createState() => _TvSettingsPageState();
}

class _TvSettingsPageState extends State<TvSettingsPage> {
  Future<void> _save<T>(SettingKey<T> setting, T value) async {
    await GStorage.putSetting(setting, value);
    if (mounted) setState(() {});
  }

  Future<void> _choose<T>(
    String title,
    T current,
    Map<T, String> options,
    ValueChanged<T> save,
  ) async {
    final result = await showDialog<T>(
      context: context,
      builder: (context) => SimpleDialog(
        backgroundColor: TvStyle.surface,
        title: Text(title),
        children: [
          for (final entry in options.entries)
            ListTile(
              autofocus: entry.key == current,
              title: Text(entry.value, style: const TextStyle(fontSize: 18)),
              trailing: entry.key == current
                  ? const Icon(Icons.check_rounded, color: TvStyle.accent)
                  : null,
              onTap: () => Navigator.pop(context, entry.key),
            ),
        ],
      ),
    );
    if (mounted && result != null && result != current) save(result);
  }

  Widget _row(
    String label,
    String value,
    VoidCallback onTap, {
    bool first = false,
  }) {
    final scale = TvStyle.scale(context);
    return Padding(
      padding: EdgeInsets.only(bottom: 10 * scale),
      child: Material(
        color: TvStyle.surface,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          autofocus: first,
          onTap: onTap,
          child: Container(
            height: 57 * scale,
            padding: EdgeInsets.symmetric(horizontal: 18 * scale),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 17 * scale,
                      fontWeight: FontWeight.w600,
                      color: TvStyle.text,
                    ),
                  ),
                ),
                Text(
                  value,
                  style: TextStyle(color: TvStyle.lilac, fontSize: 16 * scale),
                ),
                SizedBox(width: 10 * scale),
                Icon(
                  Icons.chevron_right_rounded,
                  color: TvStyle.muted,
                  size: 20 * scale,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _toggle(String title, SettingKey<bool> key, {bool first = false}) {
    final value = GStorage.getSetting(key);
    return _row(
      title,
      value ? '开' : '关',
      () => _save(key, !value),
      first: first,
    );
  }

  Widget _network(
    String title,
    SettingKey<String> key,
    AccelerationMode mode,
    List<AccelerationMode> modes, {
    bool first = false,
  }) {
    return _row(
      title,
      mode.label,
      () => _choose<String>(title, mode.name, {
        for (final item in modes) item.name: item.label,
      }, (name) => _save(key, name)),
      first: first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scale = TvStyle.scale(context);
    final skip = GStorage.getSetting(SettingsKeys.arrowKeySkipTime);
    Widget group(String title, List<Widget> children) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 19 * scale,
              color: TvStyle.accent,
              fontWeight: FontWeight.bold,
            ),
          ),
          SizedBox(height: 14 * scale),
          ...children,
        ],
      ),
    );
    return Scaffold(
      backgroundColor: TvStyle.background,
      body: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: TvStyle.inset(context),
          vertical: 36 * scale,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '电视设置',
              style: TextStyle(
                color: TvStyle.text,
                fontWeight: FontWeight.w800,
                fontSize: 29 * scale,
              ),
            ),
            SizedBox(height: 30 * scale),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                group('播放', [
                  _toggle(
                    '自动播放下一集',
                    SettingsKeys.autoPlayNext,
                    first: !widget.networkFirst,
                  ),
                  _toggle('记住播放进度', SettingsKeys.playResume),
                  _toggle('默认开启弹幕', SettingsKeys.danmakuEnabledByDefault),
                  _toggle('硬件解码', SettingsKeys.hAenable),
                  _row(
                    '快进与快退',
                    '$skip 秒',
                    () => _choose<int>('快进与快退', skip, {
                      for (final s in {5, 10, 15, 30, skip}) s: '$s 秒',
                    }, (value) => _save(SettingsKeys.arrowKeySkipTime, value)),
                  ),
                ]),
                SizedBox(width: 34 * scale),
                group('网络与应用', [
                  _network(
                    '番剧信息',
                    SettingsKeys.bangumiAcceleration,
                    BangumiAcceleration.current,
                    BangumiAcceleration.values,
                    first: widget.networkFirst,
                  ),
                  _network(
                    '海报线路',
                    SettingsKeys.imageAcceleration,
                    ImageAcceleration.current,
                    ImageAcceleration.options,
                  ),
                  _network(
                    '规则仓库',
                    SettingsKeys.rulesMirror,
                    RulesMirror.current,
                    RulesMirror.values,
                  ),
                  _toggle('启动时检查规则更新', SettingsKeys.checkPluginUpdateOnStartup),
                  _row(
                    '开源许可',
                    ApiEndpoints.version,
                    () => context.pushNamed('/settings/about/license'),
                  ),
                ]),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
