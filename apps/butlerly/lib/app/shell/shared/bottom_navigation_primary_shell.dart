import 'package:butlerly/app/shell/shared/primary_bottom_navigation.dart';
import 'package:butlerly/design_system/components/butlerly_toast.dart';
import 'package:butlerly/design_system/theme/butlerly_semantic_colors.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:flutter/material.dart';

/// Shared shell implementation for the width-driven Compact and Medium
/// presentations. Both presentations intentionally keep the same interaction
/// model and primary bottom navigation.
class BottomNavigationPrimaryShell extends StatelessWidget {
  const BottomNavigationPrimaryShell({
    required this.body,
    required this.destinations,
    required this.visualBranchIndexes,
    required this.currentIndex,
    required this.onSelected,
    required this.bodySurfaceKey,
    required this.navigationKey,
    super.key,
  });

  final Widget body;
  final Map<int, NavigationDestination> destinations;
  final List<int> visualBranchIndexes;
  final int currentIndex;
  final ValueChanged<int> onSelected;
  final Key bodySurfaceKey;
  final Key navigationKey;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final media = MediaQuery.of(context);
      final navigationHeight = primaryNavigationHeightForContext(
        context: context,
        availableWidth: constraints.maxWidth,
        destinations: destinations,
        visualBranchIndexes: visualBranchIndexes,
      );
      final toastBottomInset =
          navigationHeight +
          ButlerlySpacing.compact +
          media.padding.bottom +
          ButlerlySpacing.primaryNavigationBottomLift;
      return ButlerlyToastViewport(
        bottomInset: toastBottomInset,
        child: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              SafeArea(
                bottom: false,
                child: ColoredBox(
                  key: bodySurfaceKey,
                  color:
                      ButlerlyLayout.modeForWidth(media.size.width) ==
                          ButlerlyLayoutMode.medium
                      ? context.colors.background
                      : context.colors.subtleSurface,
                  child: body,
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: PrimaryBottomNavigation(
                  navigationKey: navigationKey,
                  destinations: destinations,
                  visualBranchIndexes: visualBranchIndexes,
                  currentIndex: currentIndex,
                  onSelected: onSelected,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
