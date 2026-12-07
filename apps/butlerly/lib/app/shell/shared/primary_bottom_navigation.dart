import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
import 'package:butlerly/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

double primaryNavigationHeightForContext({
  required BuildContext context,
  required double availableWidth,
  required Map<int, NavigationDestination> destinations,
  required List<int> visualBranchIndexes,
}) {
  final labelStyle = ButlerlyTypography.navigationLabel(
    Theme.of(context).textTheme.labelSmall!,
    color: context.colors.secondaryText,
    selected: true,
  );
  // Measure labels against the actual pill content width. At narrow widths,
  // the inset, border and destination margins can force another text line.
  final pillAvailableWidth = availableWidth - 2 * ButlerlySpacing.standard;
  final pillWidth = pillAvailableWidth > 390 ? 390.0 : pillAvailableWidth;
  final itemWidth =
      (pillWidth - 2 * ButlerlySize.dividerWidth) / visualBranchIndexes.length -
      2 * ButlerlySpacing.micro;
  final measuredHeight = compactNavigationHeightForLabels(
    textScaler: MediaQuery.textScalerOf(context),
    itemWidth: itemWidth,
    standardLabels: [
      for (final branchIndex in visualBranchIndexes)
        if (branchIndex != 2)
          compactNavigationLabel(
            context,
            destinations[branchIndex]!,
            branchIndex,
          ),
    ],
    addLabel: null,
    labelStyle: labelStyle,
    textDirection: Directionality.of(context),
  );
  // The shared measurement contract includes the legacy one-pixel edge
  // allowance. Once large text forces the navigation above its baseline
  // height, account for both sides of the new two-pixel border so the label
  // slot remains fully laid out inside the bordered content.
  if (measuredHeight <= ButlerlySize.navigationBarHeight) {
    return measuredHeight;
  }
  return measuredHeight +
      2 *
          (ButlerlySize.primaryNavigationBorderWidth -
              ButlerlySize.dividerWidth);
}

double compactNavigationHeightForLabels({
  required TextScaler textScaler,
  required double itemWidth,
  required Iterable<String> standardLabels,
  String? addLabel,
  required TextStyle labelStyle,
  required TextDirection textDirection,
}) {
  final availableWidth = itemWidth > 0 ? itemWidth : double.minPositive;

  double labelHeight(String label) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: labelStyle),
      textScaler: textScaler,
      textDirection: textDirection,
      textAlign: TextAlign.center,
    )..layout(maxWidth: availableWidth);
    return painter.height;
  }

  var maximumLabelHeight = addLabel == null ? 0.0 : labelHeight(addLabel);
  for (final label in standardLabels) {
    final height = labelHeight(label);
    if (height > maximumLabelHeight) {
      maximumLabelHeight = height;
    }
  }

  final requiredHeight =
      ButlerlySize.primaryNavigationAddIconSize +
      maximumLabelHeight +
      2 * ButlerlySize.dividerWidth;

  return requiredHeight < ButlerlySize.navigationBarHeight
      ? ButlerlySize.navigationBarHeight
      : requiredHeight;
}

String compactNavigationLabel(
  BuildContext context,
  NavigationDestination destination,
  int branchIndex,
) => switch (branchIndex) {
  0 => context.l10n.text('homeCompact'),
  1 => context.l10n.text('transactionsCompact'),
  2 => context.l10n.text('addCompact'),
  3 => context.l10n.text('toolsCompact'),
  4 => context.l10n.text('moreCompact'),
  _ => destination.label,
};

class PrimaryBottomNavigation extends StatelessWidget {
  const PrimaryBottomNavigation({
    required this.navigationKey,
    required this.destinations,
    required this.visualBranchIndexes,
    required this.currentIndex,
    required this.onSelected,
    super.key,
  });

  final Key navigationKey;
  final Map<int, NavigationDestination> destinations;
  final List<int> visualBranchIndexes;
  final int currentIndex;
  final ValueChanged<int> onSelected;

  Widget _destination(
    BuildContext context,
    NavigationDestination destination,
    int branchIndex,
    double labelSlotHeight,
  ) {
    final selected = currentIndex == branchIndex;
    final visibleLabel = compactNavigationLabel(
      context,
      destination,
      branchIndex,
    );
    final labelStyle = ButlerlyTypography.navigationLabel(
      Theme.of(context).textTheme.labelSmall!,
      color: selected
          ? context.colors.interactive
          : context.colors.secondaryText,
      selected: selected,
    );
    final baseIcon = selected
        ? (destination.selectedIcon ?? destination.icon)
        : destination.icon;
    final isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    final selectedIconColor = context.colors.navigationSelectedIcon;
    final inactiveIconColor = isDarkTheme
        ? context.colors.tertiaryText
        : context.colors.secondaryText;
    final icon = IconTheme(
      data: IconThemeData(
        size: ButlerlySize.standardIcon,
        color: selected ? selectedIconColor : inactiveIconColor,
      ),
      child: baseIcon,
    );
    return Semantics(
      button: true,
      selected: selected,
      onTap: () => onSelected(branchIndex),
      label: branchIndex == 2
          ? context.l10n.text('addTransactionAction')
          : destination.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onSelected(branchIndex),
        child: SizedBox(
          height: double.infinity,
          child: Container(
            key: selected
                ? ValueKey('primary-navigation-switch-selected-$branchIndex')
                : null,
            margin: const EdgeInsets.symmetric(
              horizontal: ButlerlySpacing.micro,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  height:
                      ButlerlySize.primaryNavigationAddIconSize -
                      2 * ButlerlySize.navigationLabelGap,
                  child: Align(
                    key: ValueKey('primary-navigation-icon-slot-$branchIndex'),
                    alignment: Alignment.center,
                    child: Transform.translate(
                      offset: const Offset(
                        0,
                        ButlerlySpacing.primaryNavigationIconDrop,
                      ),
                      child: icon,
                    ),
                  ),
                ),
                const SizedBox(height: ButlerlySize.navigationLabelGap),
                SizedBox(
                  key: ValueKey('primary-navigation-label-$branchIndex'),
                  width: double.infinity,
                  height: labelSlotHeight,
                  child: Text(
                    visibleLabel,
                    softWrap: true,
                    overflow: TextOverflow.visible,
                    textAlign: TextAlign.center,
                    style: labelStyle,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double _navigationHeight(BuildContext context, double availableWidth) {
    return primaryNavigationHeightForContext(
      context: context,
      availableWidth: availableWidth,
      destinations: destinations,
      visualBranchIndexes: visualBranchIndexes,
    );
  }

  @override
  Widget build(BuildContext context) {
    final navigationColor = context.colors.footerSurface;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Material(
      key: navigationKey,
      color: Colors.transparent,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final navigationHeight = _navigationHeight(
            context,
            constraints.maxWidth,
          );
          return SizedBox(
            height:
                navigationHeight +
                ButlerlySpacing.compact +
                bottomInset +
                ButlerlySpacing.primaryNavigationBottomLift,
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.only(
                  top: ButlerlySpacing.compact,
                  left: ButlerlySpacing.standard,
                  right: ButlerlySpacing.standard,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 390),
                  child: Container(
                    key: const ValueKey('primary-navigation-pill'),
                    width: double.infinity,
                    height: navigationHeight,
                    padding: const EdgeInsets.all(
                      ButlerlySize.primaryNavigationBorderWidth,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFC0974C), Color(0xFFF3C670)],
                      ),
                      borderRadius: BorderRadius.circular(ButlerlyRadius.pill),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: navigationColor.withValues(
                          alpha: ButlerlyOpacity.primaryNavigationSurface,
                        ),
                        borderRadius: BorderRadius.circular(
                          ButlerlyRadius.pill,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(
                          ButlerlyRadius.pill,
                        ),
                        child: Row(
                          key: const ValueKey('primary-navigation-content'),
                          children: [
                            for (final branchIndex in visualBranchIndexes)
                              Expanded(
                                child: _destination(
                                  context,
                                  destinations[branchIndex]!,
                                  branchIndex,
                                  navigationHeight -
                                      ButlerlySize
                                          .primaryNavigationAddIconSize -
                                      2 *
                                          ButlerlySize
                                              .primaryNavigationBorderWidth,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
