import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_modular/flutter_modular.dart';

import 'package:kazumi/bean/appbar/sys_app_bar.dart';
import 'package:kazumi/bean/dialog/dialog_helper.dart';
import 'package:kazumi/bean/tv/tv_style.dart';
import 'package:kazumi/pages/my/my_controller.dart';
import 'package:kazumi/pages/onboarding/steps/disclaimer_step.dart';
import 'package:kazumi/pages/onboarding/steps/mirror_settings_step.dart';
import 'package:kazumi/pages/onboarding/steps/plugin_shop_step.dart';
import 'package:kazumi/pages/onboarding/steps/update_source_step.dart';
import 'package:kazumi/plugins/plugins_controller.dart';
import 'package:kazumi/services/platform/app_exit.dart';
import 'package:kazumi/services/storage/storage.dart';
import 'package:kazumi/services/update/startup_update_check.dart';
import 'package:kazumi/utils/tv.dart';

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({
    super.key,
    required this.pluginsController,
    required this.myController,
  });

  final PluginsController pluginsController;
  final MyController myController;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

enum _OnboardingStep {
  welcome('使用约定'),
  updates('更新来源'),
  mirrors('访问加速'),
  rules('添加规则');

  const _OnboardingStep(this.label);

  final String label;
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _pageController = PageController();
  final _termsScroll = ScrollController();
  final _continueFocus = FocusNode();
  final _steps = [
    _OnboardingStep.welcome,
    if (Platform.isAndroid && !isTv) _OnboardingStep.updates,
    _OnboardingStep.mirrors,
    _OnboardingStep.rules,
  ];
  int _currentIndex = 0;
  bool _agreed = false;
  bool _busy = false;
  late bool _useGithubUpdate;

  PluginsController get _pluginsController => widget.pluginsController;
  bool get _isLastStep => _currentIndex == _steps.length - 1;

  @override
  void initState() {
    super.initState();
    _useGithubUpdate = !isTv && GStorage.getSetting(SettingsKeys.autoUpdate);
  }

  @override
  void dispose() {
    _pageController.dispose();
    _termsScroll.dispose();
    _continueFocus.dispose();
    super.dispose();
  }

  Widget _buildStep(_OnboardingStep step) => switch (step) {
        _OnboardingStep.welcome =>
          DisclaimerStep(scrollController: isTv ? _termsScroll : null),
        _OnboardingStep.updates => UpdateSourceStep(
            useGithubUpdate: _useGithubUpdate,
            onChanged: (value) {
              setState(() => _useGithubUpdate = value);
              unawaited(GStorage.putSetting(SettingsKeys.autoUpdate, value));
            },
          ),
        _OnboardingStep.mirrors => const MirrorSettingsStep(),
        _OnboardingStep.rules => PluginShopStep(
            controller: _pluginsController,
            onInstalled: isTv ? _focusContinue : null,
          ),
      };

  void _focusContinue() {
    if (mounted && ModalRoute.isCurrentOf(context) == true) {
      _continueFocus.requestFocus();
    }
  }

  void _scrollTerms(int direction) {
    if (!_termsScroll.hasClients) return;
    final position = _termsScroll.position;
    final target =
        position.pixels + direction * position.viewportDimension * .7;
    _termsScroll.jumpTo(target.clamp(0.0, position.maxScrollExtent));
  }

  String get _primaryLabel => !_agreed
      ? '同意并继续'
      : _isLastStep
          ? '开始使用'
          : '继续';

  Future<void> _navigate({required bool forward}) async {
    if (_busy || (!forward && _currentIndex == 0)) return;
    _busy = true;
    try {
      if (forward && !_agreed) setState(() => _agreed = true);
      if (forward && _isLastStep) {
        await _finish();
      } else {
        await _goToPage(_currentIndex + (forward ? 1 : -1));
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _goToPage(int index) async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pageController.jumpToPage(index);
    } else {
      await _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOutCubicEmphasized,
      );
    }
    if (isTv) _focusContinue();
  }

  Future<void> _finish() async {
    if (_pluginsController.pluginList.isEmpty) {
      final confirmed = await KazumiDialog.show<bool>(
        context: context,
        builder: (_) => const _SkipRulesDialog(),
      );
      if (confirmed != true) return;
    }
    await GStorage.putSetting(SettingsKeys.onboardingCompleted, true);
    if (!mounted) return;
    final myController = widget.myController;
    unawaited(runStartupUpdateCheck(
      isEnabled: () => !isTv && GStorage.getSetting(SettingsKeys.autoUpdate),
      checkForUpdate: () => myController.checkUpdate(type: 'auto'),
    ));
    context.navigate(GStorage.getSetting(SettingsKeys.defaultStartupPage));
  }

  Widget _buildBottomBar(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      final stacked = constraints.maxWidth < 320 ||
          MediaQuery.textScalerOf(context).scale(16) > 24;
      final secondary = TextButton(
        style: TextButton.styleFrom(
          minimumSize: const Size(88, 56),
          foregroundColor: theme.colorScheme.onSurfaceVariant,
        ),
        onPressed:
            _currentIndex == 0 ? AppExit.quit : () => _navigate(forward: false),
        child: Text(_currentIndex == 0 ? '退出' : '上一步'),
      );
      final primary = FilledButton.icon(
        focusNode: _continueFocus,
        autofocus: isTv,
        style: FilledButton.styleFrom(
          minimumSize: const Size(176, 56),
          backgroundColor: isTv ? TvStyle.accent : null,
          foregroundColor: isTv ? TvStyle.background : null,
          shape: isTv
              ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))
              : null,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          textStyle: theme.textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
        onPressed: () => _navigate(forward: true),
        iconAlignment: IconAlignment.end,
        icon: Icon(
            _isLastStep ? Icons.check_rounded : Icons.arrow_forward_rounded),
        label: Text(_primaryLabel),
      );
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: stacked
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [primary, const SizedBox(height: 4), secondary],
              )
            : Row(children: [
                secondary,
                const SizedBox(width: 16),
                if (isTv && constraints.maxWidth >= 640)
                  Expanded(
                    child: Text(
                      _currentIndex == 0
                          ? '按 ↑ ↓ 滚动阅读使用约定'
                          : _isLastStep
                              ? '按 ↑ ↓ 选择规则，按 → 返回「开始使用」'
                              : '按 ↑ 调整设置',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                  )
                else
                  const Spacer(),
                primary,
              ]),
      );
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (bool didPop, Object? result) {
          if (!didPop) unawaited(_navigate(forward: false));
        },
        child: Scaffold(
          appBar: isTv ? null : const SysAppBar(),
          backgroundColor: isTv ? TvStyle.background : null,
          body: CallbackShortcuts(
            bindings: {
              if (isTv && _currentIndex == 0) ...{
                const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                    _scrollTerms(-1),
                const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                    _scrollTerms(1),
              },
              if (isTv && _isLastStep)
                const SingleActivator(LogicalKeyboardKey.arrowRight):
                    _focusContinue,
            },
            child: SafeArea(
              top: isTv,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1184),
                  child: Padding(
                    padding: isTv
                        ? EdgeInsets.symmetric(
                            horizontal: MediaQuery.sizeOf(context).width * .04,
                            vertical: MediaQuery.sizeOf(context).height * .03,
                          )
                        : EdgeInsets.symmetric(
                            horizontal:
                                MediaQuery.sizeOf(context).width < 600 ? 20 : 32),
                    child: Column(
                      children: [
                        _OnboardingProgress(
                          labels: _steps.map((step) => step.label).toList(),
                          currentIndex: _currentIndex,
                        ),
                        Expanded(
                          child: PageView(
                            controller: _pageController,
                            physics: _agreed
                                ? null
                                : const NeverScrollableScrollPhysics(),
                            onPageChanged: (index) {
                              setState(() => _currentIndex = index);
                            },
                            children: _steps.map(_buildStep).toList(),
                          ),
                        ),
                        _buildBottomBar(context),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

class _SkipRulesDialog extends StatelessWidget {
  const _SkipRulesDialog();

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        constraints: const BoxConstraints(maxWidth: 560),
        icon: const Icon(Icons.warning_amber_rounded),
        title: const Text('暂不添加规则？'),
        content: const Text(
          '没有规则时无法搜索和播放番剧。之后也可以在规则管理中添加。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('仍然继续'),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('返回添加'),
          ),
        ],
      );
}

class _OnboardingProgress extends StatelessWidget {
  const _OnboardingProgress({
    required this.labels,
    required this.currentIndex,
  });

  final List<String> labels;
  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      label:
          '第 ${currentIndex + 1} 步，共 ${labels.length} 步，${labels[currentIndex]}',
      liveRegion: true,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 12),
          child: Column(
            children: [
              Row(children: [
                Expanded(
                  child: Text(labels[currentIndex],
                      style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.primary, fontWeight: FontWeight.w700)),
                ),
                Text('${currentIndex + 1} / ${labels.length}',
                    style: theme.textTheme.labelLarge
                        ?.copyWith(color: colors.onSurfaceVariant)),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                for (var i = 0; i < labels.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(
                    child: AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 250),
                      curve: Curves.easeInOutCubicEmphasized,
                      height: 6,
                      decoration: BoxDecoration(
                        color: i <= currentIndex
                            ? colors.primary
                            : colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ],
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
