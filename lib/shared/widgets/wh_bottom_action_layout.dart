import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

/// Ergonomic two-zone layout grounded in Mobile Thumb-Zone UI/UX standards.
///
/// Places passive context ([header]) in the upper display area and anchors
/// interactive inputs/CTAs ([actionChild] and optional [footer]) in the lower
/// thumb zone via a flexible spacer, while remaining cleanly scrollable when
/// the soft keyboard opens or on compact viewports.
class WHBottomActionLayout extends StatelessWidget {
  final Widget header;
  final Widget actionChild;
  final Widget? footer;
  final EdgeInsetsGeometry horizontalPadding;
  final double topSpacing;
  final double minGapBetweenZones;
  final bool wrapActionInSurfaceCard;

  const WHBottomActionLayout({
    super.key,
    required this.header,
    required this.actionChild,
    this.footer,
    this.horizontalPadding = const EdgeInsets.symmetric(horizontal: 20),
    this.topSpacing = 24,
    this.minGapBetweenZones = 20,
    this.wrapActionInSurfaceCard = true,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
                  padding: horizontalPadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: topSpacing),
                      header,
                      SizedBox(height: minGapBetweenZones),
                      const Spacer(),
                      if (wrapActionInSurfaceCard)
                        Container(
                          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(
                              color: AppColors.primary.withValues(alpha: 0.18),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primary.withValues(alpha: 0.08),
                                blurRadius: 24,
                                offset: const Offset(0, -4),
                              ),
                            ],
                          ),
                          child: actionChild,
                        )
                      else
                        actionChild,
                      if (footer != null) ...[
                        const SizedBox(height: 14),
                        footer!,
                      ],
                      const SizedBox(height: 16),
                    ],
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
