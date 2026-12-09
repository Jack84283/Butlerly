import 'package:butlerly/app/theme/app_theme.dart';
import 'package:butlerly/design_system/components/butlerly_action_group.dart';
import 'package:butlerly/design_system/components/butlerly_components.dart';
import 'package:butlerly/design_system/theme/butlerly_button_palette.dart';
import 'package:butlerly/design_system/theme/butlerly_responsive_design_tokens.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_button.dart';
import 'package:butlerly/design_system/tokens/butlerly_category_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_transaction_item.dart';
import 'package:butlerly/features/foundation/presentation/add_page.dart';
import 'package:butlerly/features/foundation/presentation/payment_sources_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'transparent icon button is unfilled and tappable in both themes',
    (tester) async {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        var presses = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            themeAnimationDuration: Duration.zero,
            home: Scaffold(
              body: Center(
                child: ButlerlyTransparentIconButton(
                  buttonKey: const Key('transparent-ellipsis'),
                  icon: Icons.more_horiz_rounded,
                  semanticLabel: 'More options',
                  onPressed: () => presses++,
                ),
              ),
            ),
          ),
        );

        final finder = find.byKey(const Key('transparent-ellipsis'));
        final button = tester.widget<TextButton>(finder);
        expect(button.style?.backgroundColor?.resolve({}), Colors.transparent);
        expect(
          button.style?.backgroundColor?.resolve({WidgetState.disabled}),
          Colors.transparent,
        );
        expect(button.style?.side?.resolve({}), BorderSide.none);
        expect(tester.getSize(finder), const Size(44, 44));
        expect(
          tester.widget<Icon>(find.byIcon(Icons.more_horiz_rounded)).size,
          18,
        );
        expect(find.byTooltip('More options'), findsOneWidget);

        await tester.tap(finder);
        await tester.pump();
        expect(presses, 1);
      }
    },
  );
  testWidgets(
    'shared select field clears stale text when canonical value becomes null',
    (tester) async {
      String? value = 'food';
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return ButlerlySelectField<String>(
                  label: 'Category',
                  value: value,
                  entries: const [
                    DropdownMenuEntry(value: 'food', label: 'Food'),
                    DropdownMenuEntry(value: 'travel', label: 'Travel'),
                  ],
                  onChanged: (next) => setState(() => value = next),
                  onClear: () => setState(() => value = null),
                  clearTooltip: 'Clear',
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();

      EditableText editable() =>
          tester.widget<EditableText>(find.byType(EditableText));
      expect(editable().controller.text, 'Food');

      update(() => value = null);
      await tester.pump();

      expect(value, isNull);
      expect(editable().controller.text, isEmpty);
    },
  );

  testWidgets(
    'dropdown choices have no outlines or divider lines in either mode',
    (tester) async {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            themeAnimationDuration: Duration.zero,
            home: Scaffold(
              body: ButlerlySelectField<String>(
                label: 'Category',
                value: 'food',
                entries: const [
                  DropdownMenuEntry(value: 'food', label: 'Food'),
                  DropdownMenuEntry(value: 'travel', label: 'Travel'),
                ],
                onChanged: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final dropdown = tester.widget<DropdownMenu<String>>(
          find.byType(DropdownMenu<String>),
        );
        expect(dropdown.menuStyle?.side?.resolve({}), BorderSide.none);
        expect(
          dropdown.menuStyle?.shape?.resolve({}),
          const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(
              Radius.circular(ButlerlyRadius.card),
            ),
          ),
        );
        for (final option in dropdown.dropdownMenuEntries) {
          expect(option.style?.side?.resolve({}), BorderSide.none);
        }
        await tester.tap(find.byType(DropdownMenu<String>));
        await tester.pumpAndSettle();
        expect(find.text('Travel'), findsWidgets);
        expect(find.byType(Divider), findsNothing);
      }
    },
  );

  testWidgets('data-entry pages use semantic theme backgrounds and surfaces', (
    tester,
  ) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      for (final page in [const AddPage(), const PaymentSourcesPage()]) {
        await tester.pumpWidget(MaterialApp(theme: theme, home: page));
        await tester.pumpAndSettle();

        final colors = theme.extension<ButlerlySemanticColors>()!;
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is DecoratedSliver &&
                widget.decoration is BoxDecoration &&
                (widget.decoration as BoxDecoration).color == colors.background,
          ),
          findsOneWidget,
        );
        for (final card in tester.widgetList<Card>(find.byType(Card))) {
          expect(card.color ?? theme.cardTheme.color, colors.cardSurface);
        }
      }
    }
  });

  testWidgets(
    'page content stays full width on phones and readable on wide screens',
    (tester) async {
      Future<double> contentWidth(Size size) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: const ButlerlyPage(
              title: 'Page',
              children: [SizedBox(key: Key('page-content'), height: 20)],
            ),
          ),
        );
        await tester.pumpAndSettle();
        return tester.getSize(find.byKey(const Key('page-content'))).width;
      }

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      expect(
        await contentWidth(const Size(390, 844)),
        390 - (2 * ButlerlySize.contentGutter),
      );
      expect(
        await contentWidth(const Size(1200, 900)),
        ButlerlySize.pageContentMaxWidth,
      );
    },
  );

  testWidgets('all shared card variants use one canonical visual shell', (
    tester,
  ) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Column(
            children: [
              ButlerlyCard(
                key: ValueKey('standard-card'),
                child: SizedBox(height: 20),
              ),
              ButlerlyCard(
                key: ValueKey('dashboard-card'),
                variant: ButlerlyCardVariant.dashboard,
                child: SizedBox(height: 20),
              ),
              Card(key: ValueKey('raw-card'), child: SizedBox(height: 20)),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      final cards = tester.widgetList<Card>(find.byType(Card)).toList();
      final colors = theme.extension<ButlerlySemanticColors>()!;
      expect(cards, hasLength(3));
      for (final card in cards) {
        expect(card.color ?? theme.cardTheme.color, colors.cardSurface);
        expect(
          card.elevation ?? theme.cardTheme.elevation,
          ButlerlyElevation.card,
        );
        expect(card.shadowColor ?? theme.cardTheme.shadowColor, isNotNull);
        final shape =
            (card.shape ?? theme.cardTheme.shape)! as RoundedRectangleBorder;
        expect(shape.borderRadius, BorderRadius.circular(ButlerlyRadius.card));
        expect(shape.side, BorderSide.none);
      }
    }
  });

  testWidgets('card header keeps the title anchored above large actions', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: SizedBox(
              width: 320,
              child: ButlerlyCardHeader(
                title: 'Spending trend',
                centerAction: true,
                action: SizedBox(
                  key: ValueKey('large-card-action'),
                  width: 80,
                  height: ButlerlySize.minimumTarget,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final title = find.text('Spending trend');
    final action = find.byKey(const ValueKey('large-card-action'));
    expect(title, findsOneWidget);
    expect(action, findsOneWidget);
    expect(tester.widget<Text>(title).style?.fontSize, 16);
    expect(
      tester.getTopLeft(title).dy,
      closeTo(tester.getTopLeft(action).dy, 0.01),
    );
  });

  testWidgets(
    'category badge uses identity color, wider padding, and dark-mode emphasis',
    (tester) async {
      const categoryId = 'category.food';
      const label = 'Food and dining';
      final categoryColor = ButlerlyCategoryColors.color(
        ButlerlyCategoryColorId.orange,
      );

      for (final theme in [AppTheme.light, AppTheme.dark]) {
        final darkMode = theme.brightness == Brightness.dark;
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(theme.brightness),
            theme: theme,
            themeAnimationDuration: Duration.zero,
            home: const Scaffold(
              body: SizedBox(
                width: 160,
                child: ButlerlyCategoryBadge(
                  categoryId: categoryId,
                  label: label,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        final badge = find.byType(ButlerlyCategoryBadge);
        final text = tester.widget<Text>(find.text(label));
        final decoratedBox = tester.widget<DecoratedBox>(
          find.descendant(of: badge, matching: find.byType(DecoratedBox)),
        );
        final decoration = decoratedBox.decoration as BoxDecoration;
        final padding = tester.widget<Padding>(
          find.descendant(of: badge, matching: find.byType(Padding)),
        );
        final colors = theme.extension<ButlerlySemanticColors>()!;
        final backgroundOpacity = darkMode
            ? ButlerlyTransactionItemTokens.categoryBadgeBackgroundOpacityDark
            : ButlerlyTransactionItemTokens.categoryBadgeBackgroundOpacityLight;
        final borderOpacity = darkMode
            ? ButlerlyTransactionItemTokens.categoryBadgeBorderOpacityDark
            : ButlerlyTransactionItemTokens.categoryBadgeBorderOpacityLight;
        final compositedBackground = Color.alphaBlend(
          decoration.color!,
          colors.cardSurface,
        );
        final foreground = text.style!.color!;
        final firstLuminance = foreground.computeLuminance();
        final secondLuminance = compositedBackground.computeLuminance();
        final lighter = firstLuminance > secondLuminance
            ? firstLuminance
            : secondLuminance;
        final darker = firstLuminance > secondLuminance
            ? secondLuminance
            : firstLuminance;
        final contrast = (lighter + 0.05) / (darker + 0.05);

        expect(
          padding.padding,
          const EdgeInsets.symmetric(
            horizontal:
                ButlerlyTransactionItemTokens.categoryBadgeHorizontalPadding,
            vertical:
                ButlerlyTransactionItemTokens.categoryBadgeVerticalPadding,
          ),
        );
        expect(
          decoration.color,
          categoryColor.withValues(alpha: backgroundOpacity),
        );
        expect(
          (decoration.border! as Border).top.color,
          categoryColor.withValues(alpha: borderOpacity),
        );
        expect(
          text.style?.fontSize,
          ButlerlyTransactionTypographyTokens.compact.badge,
        );
        expect(contrast, greaterThanOrEqualTo(4.5));
        expect(text.maxLines, isNull);
        expect(text.overflow, isNull);
        expect(text.softWrap, isTrue);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('custom category badge uses the persisted identity color', (
    tester,
  ) async {
    const customColorId = ButlerlyCategoryColorId.purple;
    final categoryColor = ButlerlyCategoryColors.color(customColorId);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(
          body: ButlerlyCategoryBadge(
            categoryId: 'custom.category.travel',
            customColorId: customColorId,
            label: 'Travel projects',
          ),
        ),
      ),
    );

    final badge = find.byType(ButlerlyCategoryBadge);
    final decoratedBox = tester.widget<DecoratedBox>(
      find.descendant(of: badge, matching: find.byType(DecoratedBox)),
    );
    final decoration = decoratedBox.decoration as BoxDecoration;
    expect(
      decoration.color,
      categoryColor.withValues(
        alpha: ButlerlyTransactionItemTokens.categoryBadgeBackgroundOpacityDark,
      ),
    );
    expect(
      (decoration.border! as Border).top.color,
      categoryColor.withValues(
        alpha: ButlerlyTransactionItemTokens.categoryBadgeBorderOpacityDark,
      ),
    );
    expect(find.text('Travel projects'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('category badge honors persisted custom category color', (
    tester,
  ) async {
    const customColorId = ButlerlyCategoryColorId.teal;
    final customColor = ButlerlyCategoryColors.color(customColorId);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(
          body: ButlerlyCategoryBadge(
            categoryId: 'custom.category.1',
            customColorId: customColorId,
            label: 'Custom category',
          ),
        ),
      ),
    );

    final badge = find.byType(ButlerlyCategoryBadge);
    final decoratedBox = tester.widget<DecoratedBox>(
      find.descendant(of: badge, matching: find.byType(DecoratedBox)),
    );
    final decoration = decoratedBox.decoration as BoxDecoration;
    expect(
      decoration.color,
      customColor.withValues(
        alpha: ButlerlyTransactionItemTokens.categoryBadgeBackgroundOpacityDark,
      ),
    );
    expect(
      (decoration.border! as Border).top.color,
      customColor.withValues(
        alpha: ButlerlyTransactionItemTokens.categoryBadgeBorderOpacityDark,
      ),
    );
  });

  testWidgets('page content surface fills the remaining viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const ButlerlyPage(
          title: 'Page',
          children: [SizedBox(height: 20)],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('butlerly-page-content-sliver')),
      findsOneWidget,
    );
    final surface = tester.renderObject<RenderSliver>(
      find.byKey(const ValueKey('butlerly-page-content-surface')),
    );
    expect(
      surface.geometry?.paintExtent,
      greaterThanOrEqualTo(844 - kToolbarHeight),
    );
  });

  testWidgets('action group divider spans the icon column like More cards', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ButlerlyActionGroup(
            actions: [
              ButlerlyActionItem(
                icon: Icons.search,
                title: 'Search',
                subtitle: 'Find transactions',
                onTap: () {},
              ),
              ButlerlyActionItem(
                icon: Icons.analytics_outlined,
                title: 'Analysis',
                subtitle: 'Analyze spending',
                onTap: () {},
              ),
            ],
          ),
        ),
      ),
    );

    final divider = tester.widget<Divider>(find.byType(Divider));
    expect(divider.indent, ButlerlySpacing.standard);
    expect(divider.endIndent, ButlerlySpacing.standard);
  });

  testWidgets('shared loading state is available in both themes', (
    tester,
  ) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(body: ButlerlyLoadingState(message: 'Loading')),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Loading'), findsOneWidget);
    }
  });

  testWidgets('loading status exposes live-region semantics in all themes', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    addTearDown(handle.dispose);
    for (final theme in [AppTheme.light, AppTheme.navy, AppTheme.dark]) {
      for (final message in ['Loading', '正在加载', 'Cargando']) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            themeAnimationDuration: Duration.zero,
            home: Scaffold(
              body: ButlerlyLoadingState(message: message),
            ),
          ),
        );
        final finder = find.descendant(
          of: find.byType(ButlerlyLoadingState),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                widget.properties.liveRegion == true &&
                widget.properties.label == message,
          ),
        );
        expect(finder, findsOneWidget);
        expect(find.text(message), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('visualization card provides a shared title hierarchy', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: ButlerlyVisualizationCard(
            title: 'Trend',
            child: SizedBox(key: Key('visualization-content'), height: 40),
          ),
        ),
      ),
    );

    expect(find.text('Trend'), findsOneWidget);
    expect(find.byKey(const Key('visualization-content')), findsOneWidget);
    expect(find.byType(Card), findsOneWidget);
  });

  testWidgets('card header keeps actions reachable at large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: ButlerlyCardHeader(
              title: 'Summary',
              action: TextButton(onPressed: null, child: Text('View all')),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Summary'), findsOneWidget);
    expect(find.text('View all'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('review actions inherit localized labels from the app', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: ButlerlyReviewCard(
            title: 'Review',
            reason: 'Reason',
            recommendation: 'Recommendation',
            primaryLabel: 'Confirm',
            onPrimary: () {},
            onEdit: () {},
            onDismiss: () {},
          ),
        ),
      ),
    );

    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Dismiss'), findsOneWidget);
  });

  testWidgets('compact action button uses the shared icon-size token', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ButlerlyCompactActionButton(
            onPressed: () {},
            icon: Icons.save_outlined,
            child: const Text('Save'),
          ),
        ),
      ),
    );

    expect(
      tester.widget<Icon>(find.byIcon(Icons.save_outlined)).size,
      ButlerlySize.compactActionIconSize,
    );
    expect(find.byType(OutlinedButton), findsOneWidget);
    final button = tester.widget<OutlinedButton>(find.byType(OutlinedButton));
    final palette = ButlerlyButtonPalette.resolve(
      colors: AppTheme.light.extension<ButlerlySemanticColors>()!,
      brightness: Brightness.light,
    );
    expect(button.style?.backgroundColor?.resolve({}), palette.compactFill);
    expect(
      button.style?.side?.resolve({}),
      BorderSide(color: palette.compactBorder),
    );
  });

  testWidgets('secondary text action aligns its label to the leading edge', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ButlerlySecondaryTextAction(
            onPressed: () {},
            child: const Text('View image'),
          ),
        ),
      ),
    );

    final button = tester.widget<TextButton>(find.byType(TextButton));
    expect(button.style?.alignment, Alignment.centerLeft);
    expect(find.text('View image'), findsOneWidget);
  });

  testWidgets('button bar owns responsive start-aligned action layout', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ButlerlyButtonBar(
            alignment: ButlerlyButtonBarAlignment.start,
            density: ButlerlyButtonBarDensity.compact,
            children: [
              OutlinedButton(onPressed: () {}, child: const Text('Edit')),
              FilledButton(onPressed: () {}, child: const Text('Save')),
            ],
          ),
        ),
      ),
    );

    final wrap = tester.widget<Wrap>(find.byType(Wrap));
    expect(wrap.alignment, WrapAlignment.start);
    expect(wrap.spacing, ButlerlySpacing.compact);
    expect(wrap.runSpacing, ButlerlySpacing.compact);
    expect(find.byType(OutlinedButton), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    final buttonContext = tester.element(find.byType(OutlinedButton));
    final compactStyle = Theme.of(buttonContext).outlinedButtonTheme.style!;
    expect(
      compactStyle.padding?.resolve({}),
      const EdgeInsets.symmetric(
        horizontal: ButlerlyButtonTokens.compactHorizontalPadding,
        vertical: ButlerlyButtonTokens.compactVerticalPadding,
      ),
    );
    expect(
      compactStyle.minimumSize?.resolve({}),
      const Size(
        ButlerlyButtonTokens.minimumWidth,
        ButlerlyButtonTokens.height,
      ),
    );
    expect(compactStyle.tapTargetSize, MaterialTapTargetSize.padded);
  });

  testWidgets('button bar supports zero vertical spacing', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ButlerlyButtonBar(
            alignment: ButlerlyButtonBarAlignment.start,
            density: ButlerlyButtonBarDensity.compact,
            spacing: ButlerlyButtonBarSpacing.none,
            children: [
              OutlinedButton(onPressed: () {}, child: const Text('Edit')),
            ],
          ),
        ),
      ),
    );

    final padding = tester.widget<Padding>(find.byType(Padding).first);
    expect(padding.padding, EdgeInsets.zero);
  });

  testWidgets('destructive action uses the centralized error treatment', (
    tester,
  ) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          themeAnimationDuration: Duration.zero,
          home: Scaffold(
            body: ButlerlyDestructiveButton(
              onPressed: () {},
              child: const Text('Delete'),
            ),
          ),
        ),
      );

      final colors = theme.extension<ButlerlySemanticColors>()!;
      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      final style = button.style!;
      final palette = ButlerlyButtonPalette.resolve(
        colors: colors,
        brightness: theme.brightness,
      );
      expect(style.backgroundColor?.resolve({}), palette.destructiveFill);
      expect(style.foregroundColor?.resolve({}), colors.error);
      expect(
        style.side?.resolve({}),
        BorderSide(color: palette.destructiveBorder),
      );
    }
  });
}
