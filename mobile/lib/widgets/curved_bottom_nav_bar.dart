import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class CurvedNavItem {
  const CurvedNavItem({
    required this.icon,
    required this.label,
    this.activeIcon,
  });

  final IconData icon;
  final IconData? activeIcon;
  final String label;
}

/// Floating rounded bottom navigation bar with a smooth concave notch that
/// animates horizontally to cradle the active tab inside an elevated circle.
class CurvedBottomNavBar extends StatefulWidget {
  const CurvedBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.items,
  }) : assert(items.length >= 2);

  final int currentIndex;
  final ValueChanged<int> onTap;
  final List<CurvedNavItem> items;

  static const double barHeight = 72;
  static const double circleOverhang = 22;
  static const double bottomMargin = 10;
  static const double totalContentHeight =
      circleOverhang + barHeight + bottomMargin;

  @override
  State<CurvedBottomNavBar> createState() => _CurvedBottomNavBarState();
}

class _CurvedBottomNavBarState extends State<CurvedBottomNavBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _positionAnimation;
  double _currentPosition = 0;

  @override
  void initState() {
    super.initState();
    _currentPosition = widget.currentIndex.toDouble();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _positionAnimation = AlwaysStoppedAnimation(_currentPosition);
    _controller.addListener(() {
      _currentPosition = _positionAnimation.value;
    });
  }

  @override
  void didUpdateWidget(covariant CurvedBottomNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      _positionAnimation = Tween<double>(
        begin: _currentPosition,
        end: widget.currentIndex.toDouble(),
      ).animate(
        CurvedAnimation(
          parent: _controller,
          curve: Curves.easeOutCubic,
        ),
      );
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    const horizontalMargin = 12.0;
    const innerPadding = 10.0;
    const barTop = CurvedBottomNavBar.circleOverhang;
    const barHeight = CurvedBottomNavBar.barHeight;
    const circleRadius = 24.0;
    const circleCenterY = barTop + 4.0; // circle rises ~20px above bar top
    const ringWidth = 3.5;

    final totalHeight = CurvedBottomNavBar.totalContentHeight + bottomInset;

    return SizedBox(
      height: totalHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth;
          const barLeft = horizontalMargin;
          final barWidth = totalWidth - horizontalMargin * 2;
          final slotWidth =
              (barWidth - innerPadding * 2) / widget.items.length;

          return AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final position = _positionAnimation.value;
              final activeCenterX =
                  barLeft + innerPadding + (position + 0.5) * slotWidth;
              final activeItem = widget.items[widget.currentIndex];
              final isSettled = !_controller.isAnimating ||
                  (position - widget.currentIndex).abs() < 0.35;

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Curved floating white bar with concave cutout
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _CurvedNavBarPainter(
                        centerX: activeCenterX,
                        barLeft: barLeft,
                        barRight: barLeft + barWidth,
                        barTop: barTop,
                        barBottom: barTop + barHeight,
                        barCornerRadius: 22,
                        notchRadius: circleRadius + 5.5,
                        notchDepth: (circleCenterY + circleRadius + 5.5) -
                            barTop,
                      ),
                    ),
                  ),
                  // Floating circular active button nested in the notch
                  Positioned(
                    left: activeCenterX - circleRadius,
                    top: circleCenterY - circleRadius,
                    width: circleRadius * 2,
                    height: circleRadius * 2,
                    child: IgnorePointer(
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.accent,
                            width: ringWidth,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.accent.withValues(alpha: 0.22),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Center(
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 160),
                            child: Icon(
                              activeItem.activeIcon ?? activeItem.icon,
                              key: ValueKey(widget.currentIndex),
                              size: 24,
                              color: AppColors.accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Interactive tab items (icons for inactive, aligned labels for all)
                  Positioned(
                    left: barLeft + innerPadding,
                    right: barLeft + innerPadding,
                    top: barTop,
                    height: barHeight,
                    child: Row(
                      children: List.generate(widget.items.length, (index) {
                        final item = widget.items[index];
                        final selected = index == widget.currentIndex;
                        final distance = (position - index).abs();
                        final inactiveIconOpacity =
                            (distance * 1.4).clamp(0.0, 1.0);

                        return Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => widget.onTap(index),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Opacity(
                                  opacity: selected && isSettled
                                      ? 0
                                      : inactiveIconOpacity,
                                  child: Icon(
                                    item.icon,
                                    size: 23,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 14),
                                  child: Text(
                                    item.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: selected
                                          ? AppColors.textPrimary
                                          : AppColors.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _CurvedNavBarPainter extends CustomPainter {
  const _CurvedNavBarPainter({
    required this.centerX,
    required this.barLeft,
    required this.barRight,
    required this.barTop,
    required this.barBottom,
    required this.barCornerRadius,
    required this.notchRadius,
    required this.notchDepth,
  });

  final double centerX;
  final double barLeft;
  final double barRight;
  final double barTop;
  final double barBottom;
  final double barCornerRadius;
  final double notchRadius;
  final double notchDepth;

  @override
  void paint(Canvas canvas, Size size) {
    final path = _buildPath();

    // Soft floating elevation shadow
    canvas.drawShadow(
      path,
      AppColors.accent.withValues(alpha: 0.24),
      14,
      false,
    );

    final fillPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    final borderPaint = Paint()
      ..color = AppColors.glassTint.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawPath(path, borderPaint);
  }

  Path _buildPath() {
    final r = barCornerRadius;
    final shoulderHalf = notchRadius + 13;
    final leftShoulder = math.max(barLeft + 6, centerX - shoulderHalf);
    final rightShoulder = math.min(barRight - 6, centerX + shoulderHalf);
    final rTopLeft = math.min(r, math.max(6.0, leftShoulder - barLeft));
    final rTopRight = math.min(r, math.max(6.0, barRight - rightShoulder));
    final bottomY = barTop + notchDepth;
    final curveSpan = notchRadius * 0.62;

    final path = Path()
      // Start just after the top-left corner
      ..moveTo(barLeft + rTopLeft, barTop)
      // Top edge to start of left notch shoulder
      ..lineTo(leftShoulder, barTop)
      // Smooth concave dip down to the bottom center of the notch
      ..cubicTo(
        centerX - notchRadius * 0.92,
        barTop,
        centerX - curveSpan,
        bottomY,
        centerX,
        bottomY,
      )
      // Smooth concave rise up to the right notch shoulder
      ..cubicTo(
        centerX + curveSpan,
        bottomY,
        centerX + notchRadius * 0.92,
        barTop,
        rightShoulder,
        barTop,
      )
      // Top edge to top-right corner
      ..lineTo(barRight - rTopRight, barTop)
      ..quadraticBezierTo(barRight, barTop, barRight, barTop + rTopRight)
      // Right edge
      ..lineTo(barRight, barBottom - r)
      ..quadraticBezierTo(barRight, barBottom, barRight - r, barBottom)
      // Bottom edge
      ..lineTo(barLeft + r, barBottom)
      ..quadraticBezierTo(barLeft, barBottom, barLeft, barBottom - r)
      // Left edge back to top-left corner
      ..lineTo(barLeft, barTop + rTopLeft)
      ..quadraticBezierTo(barLeft, barTop, barLeft + rTopLeft, barTop)
      ..close();

    return path;
  }

  @override
  bool shouldRepaint(covariant _CurvedNavBarPainter oldDelegate) {
    return oldDelegate.centerX != centerX ||
        oldDelegate.barLeft != barLeft ||
        oldDelegate.barRight != barRight ||
        oldDelegate.barTop != barTop ||
        oldDelegate.barBottom != barBottom ||
        oldDelegate.notchRadius != notchRadius ||
        oldDelegate.notchDepth != notchDepth;
  }
}
