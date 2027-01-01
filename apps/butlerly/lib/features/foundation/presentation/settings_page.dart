import 'dart:async';

import 'package:butlerly/app/locale/locale_provider.dart';
import 'package:butlerly/app/session/app_lock_workspace.dart';
import 'package:butlerly/app/session/mobile_app_lock.dart';
import 'package:butlerly/app/shell/adaptive_shell.dart';
import 'package:butlerly/app/theme/theme_mode_provider.dart';
import 'package:butlerly/core/application/app_lock_session.dart';
import 'package:butlerly/core/audio/butlerly_sound_feedback.dart';
import 'package:butlerly/core/di/service_locator.dart';
import 'package:butlerly/design_system/components/butlerly_brand_icon.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/components/butlerly_local_protection_banner.dart';
import 'package:butlerly/design_system/components/butlerly_modal_sheet.dart';
import 'package:butlerly/design_system/components/butlerly_toast.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
import 'package:butlerly/features/foundation/presentation/legal_licenses_page.dart';
import 'package:butlerly/features/foundation/presentation/time_zone_catalog.dart';
import 'package:butlerly/features/help/presentation/help_copy.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({this.initialSection, super.key});

  final String? initialSection;

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _appearanceKey = GlobalKey();
  final _aboutKey = GlobalKey();
  String? _scheduledSection;
  bool _savingTransactionSound = false;
  bool _enrollingAppLock = false;
  late final MobileAppLock? _mobileLock = services.isRegistered<MobileAppLock>()
      ? services<MobileAppLock>()
      : null;
  Widget? _appLockRow() {
    final mobileLock = _mobileLock;
    if (mobileLock == null) return null;
    final session = mobileLock.session;
    if (session.status == AppLockStatus.unlocked) {
      return Column(
        children: [
          _SettingsRow(
            icon: Icons.shield_outlined,
            title: context.l10n.text('appLockSettings'),
            subtitle: context.l10n.text('appLockOn'),
            onTap: () => unawaited(_editAppLock(mobileLock)),
          ),
          _SettingsRow(
            icon: Icons.lock_outline,
            title: context.l10n.text('appLockNow'),
            subtitle: context.l10n.text('appLockNowBody'),
            onTap: session.lock,
          ),
        ],
      );
    }
    if (session.status != AppLockStatus.unenrolled) return null;
    return _SettingsRow(
      icon: Icons.lock_outline,
      title: context.l10n.text('appLockSettings'),
      subtitle: context.l10n.text('appLockOff'),
      onTap: () => unawaited(_enableAppLock(mobileLock)),
    );
  }

  Future<void> _enableAppLock(MobileAppLock mobileLock) async {
    if (_enrollingAppLock) return;
    _enrollingAppLock = true;
    try {
      final availability = await mobileLock.enrollmentAvailability();
      if (!mounted) return;
      final strings = context.l10n;
      if (availability != AppLockEnrollmentAvailability.available) {
        final guidance = switch (availability) {
          AppLockEnrollmentAvailability.deviceCredential =>
            'appLockSetDeviceCredential',
          AppLockEnrollmentAvailability.unsupported =>
            'appLockUnsupportedAndroid',
          _ => 'appLockSetupUnavailable',
        };
        await showButlerlyBottomSheet<void>(
          context: context,
          builder: (sheetContext) => ButlerlySheet(
            title: Text(strings.text('appLockSettings')),
            content: Text(strings.text(guidance)),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(sheetContext),
                child: Text(strings.text('done')),
              ),
            ],
          ),
        );
        return;
      }
      final enable = await showButlerlyConfirmationSheet(
        context: context,
        title: strings.text('appLockSettings'),
        message: strings.text('appLockSetupBody'),
        cancelLabel: strings.text('cancel'),
        confirmLabel: strings.text('appLockEnableAction'),
      );
      if (!mounted || enable != true) return;
      final enrolled = await mobileLock.enroll(
        strings.text('appLockSetupReason'),
      );
      if (!enrolled && mounted) {
        ButlerlyToast.transientError(
          context,
          strings.text('appLockSetupIncomplete'),
        );
      }
    } finally {
      _enrollingAppLock = false;
    }
  }

  Future<void> _editAppLock(MobileAppLock mobileLock) async {
    final session = mobileLock.session;
    final current = session.policy;
    if (current == null || !session.canChangePolicy()) return;
    final generation = session.workspaceGeneration;
    var enabled = true;
    var idleLimit = current.idleLimit;
    var background = current.lockOnBackground;
    final result = await showButlerlyBottomSheet<({AppLockPolicy? policy})>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => ButlerlySheet(
          title: Text(context.l10n.text('appLockSettings')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                title: Text(context.l10n.text('appLockEnabled')),
                subtitle: Text(context.l10n.text('appLockLaunchPolicy')),
                value: enabled,
                onChanged: (value) => setSheetState(() => enabled = value),
              ),
              if (enabled) ...[
                DropdownButtonFormField<AppLockIdleLimit>(
                  initialValue: idleLimit,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: context.l10n.text('appLockIdleDelay'),
                  ),
                  items: [
                    for (final limit in AppLockIdleLimit.values)
                      DropdownMenuItem(
                        value: limit,
                        child: Text(
                          context.l10n.text(
                            limit == AppLockIdleLimit.oneMinute
                                ? 'appLockOneMinute'
                                : 'appLockMinutes',
                            {'minutes': '${limit.minutes}'},
                          ),
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setSheetState(() => idleLimit = value);
                  },
                ),
                SwitchListTile(
                  title: Text(context.l10n.text('appLockBackground')),
                  value: background,
                  onChanged: (value) => setSheetState(() => background = value),
                ),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: ButlerlySpacing.standard,
                ),
                child: Text(context.l10n.text('appLockAppSwitcherPrivacy')),
              ),
            ],
          ),
          actions: [
            ButlerlyCancelButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.l10n.text('cancel')),
            ),
            FilledButton(
              onPressed:
                  enabled &&
                      idleLimit == current.idleLimit &&
                      background == current.lockOnBackground
                  ? null
                  : () => Navigator.pop(context, (
                      policy: enabled
                          ? AppLockPolicy(
                              idleLimit: idleLimit,
                              lockOnBackground: background,
                            )
                          : null,
                    )),
              child: Text(context.l10n.text('save')),
            ),
          ],
        ),
      ),
    );
    if (result == null ||
        !mounted ||
        generation != session.workspaceGeneration) {
      return;
    }
    final saved = await mobileLock.changePolicy(
      result.policy,
      context.l10n.text('appLockChangeReason'),
    );
    if (!saved && mounted && session.canShowWorkspace) {
      ButlerlyToast.transientError(
        context,
        context.l10n.text('appLockChangeIncomplete'),
      );
    }
  }

  late final Future<String> _desktopVersion = rootBundle
      .loadString('pubspec.yaml')
      .then((contents) {
        return RegExp(
              r'^version:\s*([^\s#]+)',
              multiLine: true,
            ).firstMatch(contents)?.group(1) ??
            '—';
      })
      .catchError((Object _) => '—');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleInitialScroll();
  }

  @override
  void didUpdateWidget(covariant SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialSection != widget.initialSection) {
      _scheduleInitialScroll();
    }
  }

  void _scheduleInitialScroll() {
    final section = widget.initialSection;
    if (section == null || section == _scheduledSection) return;
    _scheduledSection = section;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = switch (section) {
        'appearance' => _appearanceKey,
        'about' => _aboutKey,
        _ => null,
      };
      final targetContext = target?.currentContext;
      if (targetContext != null) {
        Scrollable.ensureVisible(
          targetContext,
          alignment: 0.0,
          duration: ButlerlyMotion.responsive(context, ButlerlyMotion.fast),
        );
      }
    });
  }

  Future<void> _editDisplayName(String currentName) async {
    // Let the text field own its controller for the entire sheet lifecycle.
    // A route can keep building during its exit animation after pop returns.
    var editedName = currentName;
    final updated = await showButlerlyBottomSheet<String>(
      context: context,
      builder: (sheetContext) => ButlerlySheet(
        title: Text(sheetContext.l10n.text('displayName')),
        content: TextFormField(
          inputFormatters: AppLockWorkspace.textInputFormatters(context),
          key: const ValueKey('settings-display-name-input'),
          initialValue: currentName,
          onChanged: (value) => editedName = value,
          autofocus: true,
          maxLength: 10,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            hintText: sheetContext.l10n.text('displayNameHint'),
          ),
        ),
        actions: [
          ButlerlyCancelButton(
            onPressed: () => Navigator.of(sheetContext).pop(),
            child: Text(sheetContext.l10n.text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(sheetContext).pop(editedName.trim()),
            child: Text(sheetContext.l10n.text('save')),
          ),
        ],
      ),
    );
    if (updated != null && mounted) {
      await ref
          .read(userPreferenceProvider.notifier)
          .saveChanges(displayName: updated);
    }
  }

  Future<void> _setTransactionSaveSoundEnabled(bool value) async {
    // Disable both controls until persistence completes, preventing
    // overlapping sound writes and stale confirmation playback.
    if (_savingTransactionSound) return;
    final current = ref.read(userPreferenceProvider).value;
    if (current == null || current.transactionSaveSoundEnabled == value) {
      return;
    }
    setState(() => _savingTransactionSound = true);
    var saved = false;
    try {
      saved = await ref
          .read(userPreferenceProvider.notifier)
          .saveChanges(transactionSaveSoundEnabled: value);
    } finally {
      if (mounted) setState(() => _savingTransactionSound = false);
    }
    if (saved &&
        value &&
        mounted &&
        ref.read(userPreferenceProvider).value?.transactionSaveSoundEnabled ==
            true) {
      // Preview only the committed, still-enabled preference.
      unawaited(ButlerlySoundFeedback.playCreated());
    }
  }

  Future<void> _chooseDesktopValue<T>({
    required String label,
    required T value,
    required List<DropdownMenuItem<T>> options,
    required ValueChanged<T> onChanged,
  }) async {
    final selected = await showButlerlySelectionSheet<T>(
      context: context,
      title: label,
      selectedValue: value,
      options: [
        for (final option in options)
          ButlerlySelectionOption(
            value: option.value as T,
            child: option.child,
          ),
      ],
    );
    if (selected != null && mounted) onChanged(selected);
  }

  Future<void> _changeTimeZone(String selectedId) async {
    final chosen = await showButlerlyTimeZonePicker(
      context,
      selectedId: selectedId,
    );
    if (chosen != null && mounted && chosen != selectedId) {
      await ref
          .read(userPreferenceProvider.notifier)
          .saveChanges(timeZoneId: chosen);
    }
  }

  Widget _buildDesktopMore(BuildContext context) {
    final appearance = ref.watch(appearanceProvider);
    final preference = ref.watch(userPreferenceProvider).value;
    final locale = preference == null
        ? Localizations.localeOf(context)
        : Locale(preference.locale);
    final l10n = context.l10n;

    Widget tile(
      IconData icon,
      String label,
      String value,
      VoidCallback? onTap,
    ) => _DesktopMoreRow(icon: icon, title: label, value: value, onTap: onTap);

    final preferences = <Widget>[
      tile(
        Icons.volume_up_outlined,
        l10n.text('transactionSaveSound'),
        l10n.text(
          preference == null
              ? 'loading'
              : _savingTransactionSound
              ? 'saving'
              : preference.transactionSaveSoundEnabled
              ? 'enabled'
              : 'disabled',
        ),
        preference == null || _savingTransactionSound
            ? null
            : () => _chooseDesktopValue<bool>(
                label: l10n.text('transactionSaveSound'),
                value: preference.transactionSaveSoundEnabled,
                options: [
                  DropdownMenuItem(
                    value: true,
                    child: Text(l10n.text('enabled')),
                  ),
                  DropdownMenuItem(
                    value: false,
                    child: Text(l10n.text('disabled')),
                  ),
                ],
                onChanged: (value) =>
                    unawaited(_setTransactionSaveSoundEnabled(value)),
              ),
      ),
      tile(
        Icons.person_outline_rounded,
        l10n.text('displayName'),
        preference?.displayName.isNotEmpty == true
            ? preference!.displayName
            : l10n.text('displayNameNotSet'),
        () => _editDisplayName(preference?.displayName ?? ''),
      ),
      tile(
        Icons.palette_outlined,
        l10n.text('appearance'),
        l10n.text(appearance.name),
        () => _chooseDesktopValue<ButlerlyAppearance>(
          label: l10n.text('appearance'),
          value: appearance,
          options: [
            DropdownMenuItem(
              value: ButlerlyAppearance.system,
              child: Text(l10n.text('system')),
            ),
            DropdownMenuItem(
              value: ButlerlyAppearance.light,
              child: Text(l10n.text('light')),
            ),
            DropdownMenuItem(
              value: ButlerlyAppearance.navy,
              child: Text(l10n.text('navy')),
            ),
            DropdownMenuItem(
              value: ButlerlyAppearance.dark,
              child: Text(l10n.text('dark')),
            ),
          ],
          onChanged: (value) => ref
              .read(userPreferenceProvider.notifier)
              .saveChanges(appearance: value.name),
        ),
      ),
      tile(
        Icons.color_lens_outlined,
        l10n.text('colorTheme'),
        l10n.text(preference?.colorTheme ?? 'butlerRed'),
        () => _chooseDesktopValue<String>(
          label: l10n.text('colorTheme'),
          value: preference?.colorTheme ?? 'butlerRed',
          options: [
            DropdownMenuItem(
              value: 'butlerRed',
              child: Text(l10n.text('butlerRed')),
            ),
            DropdownMenuItem(
              value: 'skyBlue',
              child: Text(l10n.text('skyBlue')),
            ),
            DropdownMenuItem(value: 'green', child: Text(l10n.text('green'))),
          ],
          onChanged: (value) => ref
              .read(userPreferenceProvider.notifier)
              .saveChanges(colorTheme: value),
        ),
      ),
      tile(
        Icons.language_rounded,
        l10n.text('language'),
        l10n.text(switch (locale.languageCode) {
          'es' => 'spanish',
          'zh' => 'chinese',
          _ => 'english',
        }),
        () => _chooseDesktopValue<String>(
          label: l10n.text('language'),
          value: locale.languageCode,
          options: [
            DropdownMenuItem(value: 'en', child: Text(l10n.text('english'))),
            DropdownMenuItem(value: 'es', child: Text(l10n.text('spanish'))),
            DropdownMenuItem(value: 'zh', child: Text(l10n.text('chinese'))),
          ],
          onChanged: (value) => ref
              .read(userPreferenceProvider.notifier)
              .saveChanges(locale: value),
        ),
      ),
      tile(
        Icons.currency_exchange_rounded,
        l10n.text('baseCurrency'),
        preference?.baseCurrency.value ?? 'USD',
        () => _chooseDesktopValue<String>(
          label: l10n.text('baseCurrency'),
          value: preference?.baseCurrency.value ?? 'USD',
          options: const ['USD', 'EUR', 'GBP', 'CNY', 'JPY']
              .map((code) => DropdownMenuItem(value: code, child: Text(code)))
              .toList(),
          onChanged: (value) => ref
              .read(userPreferenceProvider.notifier)
              .saveChanges(baseCurrency: value),
        ),
      ),
      tile(
        Icons.schedule_rounded,
        l10n.text('timeZone'),
        timeZoneLabelFor(preference?.timeZoneId ?? 'UTC', locale),
        preference == null
            ? null
            : () => unawaited(_changeTimeZone(preference.timeZoneId)),
      ),
    ];

    return ButlerlyPage(
      title: l10n.text('more'),
      subtitle: l10n.text('moreDescription'),
      fullWidth: true,
      children: [
        ButlerlyLocalProtectionBanner(
          surfaceKey: const ValueKey('desktop-more-protection'),
          title: l10n.text('localOnlyProtection'),
          description: l10n.text('localOnlyProtectionBody'),
          dense: true,
        ),
        const SizedBox(height: ButlerlySpacing.standard),
        LayoutBuilder(
          builder: (context, constraints) {
            final left = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DesktopMoreCard(
                  key: _appearanceKey,
                  title: l10n.text('preferences'),
                  icon: Icons.tune_rounded,
                  children: preferences,
                ),
                const SizedBox(height: ButlerlySpacing.small),
                _DesktopMoreCard(
                  title: l10n.text('privacyAndData'),
                  icon: Icons.shield_outlined,
                  description: l10n.text('desktopPrivacyDescription'),
                  children: [
                    ?_appLockRow(),
                    _DesktopMoreRow(
                      title: l10n.text('backupRecoveryTitle'),
                      value: l10n.text('backupShortcutDescription'),
                      onTap: () => context.go('/privacy-data?section=backup'),
                    ),
                    _DesktopMoreRow(
                      title: l10n.text('managePrivacyData'),
                      onTap: () => context.go('/privacy-data?section=manage'),
                    ),
                  ],
                ),
              ],
            );
            final right = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DesktopMoreCard(
                  key: _aboutKey,
                  title: l10n.text('about'),
                  icon: Icons.info_outline_rounded,
                  children: [
                    _DesktopMoreRow(
                      title: HelpCopy.text(context, 'title'),
                      onTap: () => context.go('/help'),
                    ),
                    _DesktopMoreRow(
                      title: l10n.text('legalLicenses'),
                      onTap: () => context.push('/legal-licenses'),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(
                        top: ButlerlySpacing.small,
                      ),
                      child: ButlerlyBrandVersionTile(
                        centered: true,
                        appName: l10n.text('appName'),
                        versionLabel: l10n.text('appVersionLabel'),
                        version: _desktopVersion,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: ButlerlySpacing.small),
                _DesktopMoreCard(
                  title: l10n.text('financialSettings'),
                  icon: Icons.savings_outlined,
                  children: [
                    _DesktopMoreRow(
                      title: l10n.text('financialProfile'),
                      onTap: () => context.push('/financial-profile'),
                    ),
                    _DesktopMoreRow(
                      title: l10n.text('budgetSettings'),
                      onTap: () => context.push('/budgets'),
                    ),
                  ],
                ),
              ],
            );
            if (constraints.maxWidth < 720) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  left,
                  const SizedBox(height: ButlerlySpacing.cardGap),
                  right,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: left),
                const SizedBox(width: ButlerlySpacing.cardGap),
                Expanded(flex: 5, child: right),
              ],
            );
          },
        ),
        const SizedBox(height: ButlerlySpacing.section),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final appearance = ref.watch(appearanceProvider);
    final preference = ref.watch(userPreferenceProvider).value;
    final locale = preference == null
        ? Localizations.localeOf(context)
        : Locale(preference.locale);
    if (effectiveButlerlyLayoutMode(
          context,
          MediaQuery.sizeOf(context).width,
        ) ==
        ButlerlyLayoutMode.wide) {
      return _buildDesktopMore(context);
    }
    return ButlerlyPage(
      title: context.l10n.text('more'),
      children: [
        _LocalOnlyBanner(),
        ButlerlySectionHeader(title: context.l10n.text('preferences')),
        _SettingsSectionCard(
          children: [
            SwitchListTile(
              key: const ValueKey('transaction-save-sound-setting'),
              secondary: _SettingsIcon(icon: Icons.volume_up_outlined),
              title: Text(context.l10n.text('transactionSaveSound')),
              subtitle: Text(
                context.l10n.text('transactionSaveSoundBody'),
                style: _settingsSubtitleStyle(context),
              ),
              value: preference?.transactionSaveSoundEnabled ?? true,
              onChanged: preference == null || _savingTransactionSound
                  ? null
                  : (value) =>
                        unawaited(_setTransactionSaveSoundEnabled(value)),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: ButlerlySpacing.standard,
              ),
            ),
          ],
        ),
        ButlerlySectionHeader(
          key: _appearanceKey,
          title: context.l10n.text('appearance'),
        ),
        _SettingsSectionCard(
          children: [
            _SettingsRow(
              icon: Icons.person_outline_rounded,
              title: context.l10n.text('displayName'),
              titleStyle: ButlerlyTypography.pageIntro(
                Theme.of(context).textTheme.titleMedium ?? const TextStyle(),
              ),
              subtitle: preference?.displayName.isNotEmpty == true
                  ? preference!.displayName
                  : context.l10n.text('displayNameNotSet'),
              onTap: () => _editDisplayName(preference?.displayName ?? ''),
            ),
            _SettingsDropdownRow<ButlerlyAppearance>(
              value: appearance,
              label: context.l10n.text('appearance'),
              icon: Icons.palette_outlined,
              items: [
                DropdownMenuItem(
                  value: ButlerlyAppearance.system,
                  child: Text(context.l10n.text('system')),
                ),
                DropdownMenuItem(
                  value: ButlerlyAppearance.light,
                  child: Text(context.l10n.text('light')),
                ),
                DropdownMenuItem(
                  value: ButlerlyAppearance.navy,
                  child: Text(context.l10n.text('navy')),
                ),
                DropdownMenuItem(
                  value: ButlerlyAppearance.dark,
                  child: Text(context.l10n.text('dark')),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  ref
                      .read(userPreferenceProvider.notifier)
                      .saveChanges(appearance: value.name);
                }
              },
            ),
            _SettingsDropdownRow<String>(
              value: preference?.colorTheme ?? 'butlerRed',
              label: context.l10n.text('colorTheme'),
              icon: Icons.color_lens_outlined,
              items: [
                DropdownMenuItem(
                  value: 'butlerRed',
                  child: Text(context.l10n.text('butlerRed')),
                ),
                DropdownMenuItem(
                  value: 'skyBlue',
                  child: Text(context.l10n.text('skyBlue')),
                ),
                DropdownMenuItem(
                  value: 'green',
                  child: Text(context.l10n.text('green')),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  ref
                      .read(userPreferenceProvider.notifier)
                      .saveChanges(colorTheme: value);
                }
              },
            ),
            _SettingsDropdownRow<String>(
              value: locale.languageCode,
              label: context.l10n.text('language'),
              icon: Icons.language_rounded,
              items: [
                DropdownMenuItem(
                  value: 'en',
                  child: Text(context.l10n.text('english')),
                ),
                DropdownMenuItem(
                  value: 'es',
                  child: Text(context.l10n.text('spanish')),
                ),
                DropdownMenuItem(
                  value: 'zh',
                  child: Text(context.l10n.text('chinese')),
                ),
              ],
              onChanged: (value) {
                if (value != null) {
                  ref
                      .read(userPreferenceProvider.notifier)
                      .saveChanges(locale: value);
                }
              },
            ),
            _SettingsDropdownRow<String>(
              value: preference?.baseCurrency.value ?? 'USD',
              label: context.l10n.text('baseCurrency'),
              icon: Icons.currency_exchange_rounded,
              items: const ['USD', 'EUR', 'GBP', 'CNY', 'JPY']
                  .map(
                    (code) => DropdownMenuItem(value: code, child: Text(code)),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  ref
                      .read(userPreferenceProvider.notifier)
                      .saveChanges(baseCurrency: value);
                }
              },
            ),
            _SettingsRow(
              icon: Icons.schedule_rounded,
              title: context.l10n.text('timeZone'),
              subtitle: timeZoneLabelFor(
                preference?.timeZoneId ?? 'UTC',
                locale,
              ),
              onTap: () {
                if (preference != null) {
                  unawaited(_changeTimeZone(preference.timeZoneId));
                }
              },
            ),
          ],
        ),
        ButlerlySectionHeader(title: context.l10n.text('privacyAndData')),
        _SettingsSectionCard(
          children: [
            ?_appLockRow(),
            _SettingsRow(
              icon: Icons.backup_outlined,
              title: context.l10n.text('backupRecoveryTitle'),
              subtitle: context.l10n.text('backupShortcutDescription'),
              onTap: () => context.go('/privacy-data?section=backup'),
            ),
            _SettingsRow(
              icon: Icons.privacy_tip_outlined,
              title: context.l10n.text('managePrivacyData'),
              subtitle: context.l10n.text('privacyAndDataBody'),
              onTap: () => context.go('/privacy-data?section=manage'),
            ),
          ],
        ),
        ButlerlySectionHeader(title: context.l10n.text('financialSettings')),
        _SettingsSectionCard(
          children: [
            _SettingsRow(
              icon: Icons.savings_outlined,
              title: context.l10n.text('budgetSettings'),
              subtitle: context.l10n.text('budgetSettingsBody'),
              onTap: () => context.push('/budgets'),
            ),
            _SettingsRow(
              icon: Icons.person_search_outlined,
              title: context.l10n.text('financialProfile'),
              subtitle: context.l10n.text('financialProfileBody'),
              onTap: () => context.push('/financial-profile'),
            ),
          ],
        ),
        ButlerlySectionHeader(
          key: _aboutKey,
          title: context.l10n.text('about'),
        ),
        _SettingsSectionCard(
          children: [
            _SettingsRow(
              icon: Icons.help_outline_rounded,
              title: HelpCopy.text(context, 'title'),
              subtitle: HelpCopy.text(context, 'subtitle'),
              onTap: () => context.go('/help'),
            ),
            _SettingsRow(
              icon: Icons.gavel_outlined,
              title: context.l10n.text('legalLicenses'),
              subtitle: context.l10n.text('legalLicensesBody'),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const LegalLicensesPage()),
              ),
            ),
            ButlerlyBrandVersionTile(
              centered: true,
              appName: context.l10n.text('appName'),
              versionLabel: context.l10n.text('appVersionLabel'),
              version: _desktopVersion,
            ),
          ],
        ),
        const SizedBox(height: ButlerlySpacing.structural),
      ],
    );
  }
}

class _DesktopMoreCard extends StatelessWidget {
  const _DesktopMoreCard({
    required this.title,
    required this.icon,
    required this.children,
    this.description,
    super.key,
  });

  final String title;
  final IconData icon;
  final String? description;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: context.colors.cardSurface,
      border: Border.all(color: context.colors.cardDivider),
      borderRadius: BorderRadius.circular(ButlerlyRadius.standard),
    ),
    padding: const EdgeInsets.symmetric(
      horizontal: ButlerlySpacing.standard,
      vertical: ButlerlySpacing.small,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 22, color: context.colors.primaryText),
            const SizedBox(width: ButlerlySpacing.standard),
            Expanded(
              child: Text(
                title,
                style: ButlerlyTypography.settingTitle(
                  Theme.of(context).textTheme.titleMedium ?? const TextStyle(),
                ),
              ),
            ),
          ],
        ),
        if (description != null) ...[
          const SizedBox(height: ButlerlySpacing.xxs),
          Padding(
            padding: const EdgeInsets.only(left: 38),
            child: Text(
              description!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: context.colors.secondaryText,
              ),
            ),
          ),
        ],
        const SizedBox(height: ButlerlySpacing.compact),
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0)
            Divider(height: 1, thickness: 1, color: context.colors.cardDivider),
          children[i],
        ],
      ],
    ),
  );
}

class _DesktopMoreRow extends StatelessWidget {
  const _DesktopMoreRow({
    required this.title,
    this.icon,
    this.value,
    this.onTap,
  });

  final String title;
  final IconData? icon;
  final String? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    excludeSemantics: true,
    button: true,
    enabled: onTap != null,
    label: title,
    value: value,
    onTap: onTap,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: ButlerlySize.minimumTarget,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: ButlerlySpacing.compact,
            ),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 19, color: context.colors.secondaryText),
                  const SizedBox(width: ButlerlySpacing.standard),
                ] else
                  const SizedBox(width: 38),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                if (value != null) ...[
                  const SizedBox(width: ButlerlySpacing.compact),
                  SizedBox(
                    key: const ValueKey('desktop-more-value-column'),
                    width: 140,
                    child: Text(
                      value!,
                      textAlign: TextAlign.end,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.colors.secondaryText,
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: ButlerlySpacing.compact),
                Icon(
                  Icons.chevron_right_rounded,
                  color: context.colors.tertiaryText,
                  size: 18,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _LocalOnlyBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.colors.selection,
      borderRadius: BorderRadius.circular(ButlerlyRadius.standard),
      border: Border.all(
        color: context.colors.interactive.withValues(alpha: 0.25),
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.all(ButlerlySpacing.standard),
      child: Row(
        children: [
          Container(
            width: ButlerlySize.preferredTarget,
            height: ButlerlySize.preferredTarget,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.colors.brand.withValues(alpha: 0.2),
            ),
            child: Icon(
              _settingsIcon(context, Icons.lock_outline_rounded),
              color: context.colors.interactive,
            ),
          ),
          const SizedBox(width: ButlerlySpacing.standard),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.text('localOnlyStatus'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: ButlerlySpacing.xxs),
                Text(
                  context.l10n.text('localOnlyBody'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Icon(
            _settingsIcon(context, Icons.check_rounded),
            color: context.colors.success,
          ),
        ],
      ),
    ),
  );
}

class _SettingsIcon extends StatelessWidget {
  const _SettingsIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 36,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: context.colors.selection,
    ),
    child: Icon(
      _settingsIcon(context, icon),
      size: 19,
      color: context.colors.interactive,
    ),
  );
}

IconData _settingsIcon(BuildContext context, IconData material) {
  if (kIsWeb || Theme.of(context).platform != TargetPlatform.iOS) {
    return material;
  }
  return switch (material) {
    Icons.lock_outline_rounded => CupertinoIcons.lock,
    Icons.check_rounded => CupertinoIcons.check_mark,
    Icons.palette_outlined => CupertinoIcons.paintbrush,
    Icons.color_lens_outlined => CupertinoIcons.paintbrush_fill,
    Icons.language_rounded => CupertinoIcons.globe,
    Icons.currency_exchange_rounded => CupertinoIcons.money_dollar_circle,
    Icons.schedule_rounded => CupertinoIcons.clock,
    Icons.privacy_tip_outlined => CupertinoIcons.lock_shield,
    Icons.cloud_off_outlined => CupertinoIcons.cloud,
    Icons.auto_awesome_outlined => CupertinoIcons.sparkles,
    Icons.gavel_outlined => CupertinoIcons.doc_text,
    Icons.chevron_right_rounded => CupertinoIcons.chevron_right,
    Icons.keyboard_arrow_down_rounded => CupertinoIcons.chevron_down,
    _ => material,
  };
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.titleStyle,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final TextStyle? titleStyle;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: ButlerlySpacing.standard,
        vertical: ButlerlySpacing.xxs,
      ),
      leading: _SettingsIcon(icon: _settingsIcon(context, icon)),
      title: Text(
        title,
        style: titleStyle ?? Theme.of(context).textTheme.titleMedium,
      ),
      subtitle: Text(subtitle, style: _settingsSubtitleStyle(context)),
      trailing: Icon(
        _settingsIcon(context, Icons.chevron_right_rounded),
        color: context.colors.tertiaryText,
      ),
      onTap: onTap,
    ),
  );
}

TextStyle? _settingsSubtitleStyle(BuildContext context) => Theme.of(
  context,
).textTheme.bodySmall?.copyWith(color: context.colors.secondaryText);

class _SettingsSectionCard extends StatelessWidget {
  const _SettingsSectionCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ButlerlyCard(
    padding: EdgeInsets.zero,
    child: ButlerlySeparatedList(children: children),
  );
}

class _SettingsDropdownRow<T> extends StatelessWidget {
  const _SettingsDropdownRow({
    required this.value,
    required this.label,
    required this.icon,
    required this.items,
    required this.onChanged,
  });

  final T value;
  final String label;
  final IconData icon;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  Future<void> _select(BuildContext context) async {
    final selected = await showButlerlySelectionSheet<T>(
      context: context,
      title: label,
      selectedValue: value,
      options: [
        for (final item in items)
          ButlerlySelectionOption(value: item.value as T, child: item.child),
      ],
    );
    if (selected != null) onChanged(selected);
  }

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(
      horizontal: ButlerlySpacing.standard,
      vertical: ButlerlySpacing.xxs,
    ),
    leading: _SettingsIcon(icon: _settingsIcon(context, icon)),
    title: Text(label, style: Theme.of(context).textTheme.bodySmall),
    subtitle: _selectedItem(context),
    trailing: Icon(
      _settingsIcon(context, Icons.keyboard_arrow_down_rounded),
      color: context.colors.tertiaryText,
    ),
    dense: true,
    minVerticalPadding: ButlerlySpacing.compact,
    onTap: items.isEmpty ? null : () => _select(context),
  );

  Widget _selectedItem(BuildContext context) {
    if (items.isEmpty) {
      return Text(context.l10n.text('notAvailable'));
    }
    final selected = items.where((item) => item.value == value);
    return DefaultTextStyle.merge(
      style: Theme.of(context).textTheme.bodyLarge,
      child: (selected.isNotEmpty ? selected.first : items.first).child,
    );
  }
}
