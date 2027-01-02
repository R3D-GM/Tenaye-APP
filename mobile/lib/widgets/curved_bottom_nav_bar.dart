import 'dart:math' as math;
import 'dart:ui';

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

/// Floating frosted Liquid Glass bottom navigation bar with a smooth concave
/// notch that animates horizontally to cradle the active tab in an elevated
/// glossy circular button.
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
      duration: const Duration(milliseconds: 320),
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
    const circleCenterY = barTop + 4.0;
    const ringWidth = 3.2;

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

              final geometry = _CurvedNavGeometry(
                centerX: activeCenterX,
                barLeft: barLeft,
                barRight: barLeft + barWidth,
                barTop: barTop,
                barBottom: barTop + barHeight,
                barCornerRadius: 24,
                notchRadius: circleRadius + 5.5,
                notchDepth: (circleCenterY + circleRadius + 5.5) - barTop,
              );

              // Subtle tactile pop during transition
              final progress = _controller.isAnimating ? _controller.value : 1;
              final bounceScale =
                  1.0 + math.sin(progress * math.pi) * 0.08;

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Soft ambient shadow beneath the curved glass bar
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _CurvedNavShadowPainter(geometry: geometry),
                    ),
                  ),
                  // Real frosted Liquid Glass backdrop clipped to the notch shape
                  Positioned.fill(
                    child: ClipPath(
                      clipper: _CurvedNavBarClipper(geometry: geometry),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                        child: CustomPaint(
                          painter: _CurvedNavGlassPainter(geometry: geometry),
                        ),
                      ),
                    ),
                  ),
                  // Floating glossy circular active button nested in the notch
                  Positioned(
                    left: activeCenterX - circleRadius,
                    top: circleCenterY - circleRadius,
                    width: circleRadius * 2,
                    height: circleRadius * 2,
                    child: IgnorePointer(
                      child: Transform.scale(
                        scale: bounceScale,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Colors.white.withValues(alpha: 0.96),
                                AppColors.accentSoft.withValues(alpha: 0.88),
                              ],
                            ),
                            border: Border.all(
                              color: AppColors.accent,
                              width: ringWidth,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.accent.withValues(alpha: 0.28),
                                blurRadius: 14,
                                offset: const Offset(0, 5),
                              ),
                              BoxShadow(
                                color: Colors.white.withValues(alpha: 0.7),
                                blurRadius: 4,
                                offset: const Offset(-1, -1),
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

class _CurvedNavGeometry {
  const _CurvedNavGeometry({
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

  Path buildPath() {
    final r = barCornerRadius;
    final shoulderHalf = notchRadius + 13;
    final leftShoulder = math.max(barLeft + 6, centerX - shoulderHalf);
    final rightShoulder = math.min(barRight - 6, centerX + shoulderHalf);
    final rTopLeft = math.min(r, math.max(6.0, leftShoulder - barLeft));
    final rTopRight = math.min(r, math.max(6.0, barRight - rightShoulder));
    final bottomY = barTop + notchDepth;
    final curveSpan = notchRadius * 0.62;

    return Path()
      ..moveTo(barLeft + rTopLeft, barTop)
      ..lineTo(leftShoulder, barTop)
      ..cubicTo(
        centerX - notchRadius * 0.92,
        barTop,
        centerX - curveSpan,
        bottomY,
        centerX,
        bottomY,
      )
      ..cubicTo(
        centerX + curveSpan,
        bottomY,
        centerX + notchRadius * 0.92,
        barTop,
        rightShoulder,
        barTop,
      )
      ..lineTo(barRight - rTopRight, barTop)
      ..quadraticBezierTo(barRight, barTop, barRight, barTop + rTopRight)
      ..lineTo(barRight, barBottom - r)
      ..quadraticBezierTo(barRight, barBottom, barRight - r, barBottom)
      ..lineTo(barLeft + r, barBottom)
      ..quadraticBezierTo(barLeft, barBottom, barLeft, barBottom - r)
      ..lineTo(barLeft, barTop + rTopLeft)
      ..quadraticBezierTo(barLeft, barTop, barLeft + rTopLeft, barTop)
      ..close();
  }

  bool sameAs(_CurvedNavGeometry other) =>
      centerX == other.centerX &&
      barLeft == other.barLeft &&
      barRight == other.barRight &&
      barTop == other.barTop &&
      barBottom == other.barBottom &&
      notchRadius == other.notchRadius &&
      notchDepth == other.notchDepth;
}

class _CurvedNavBarClipper extends CustomClipper<Path> {
  const _CurvedNavBarClipper({required this.geometry});

  final _CurvedNavGeometry geometry;

  @override
  Path getClip(Size size) => geometry.buildPath();

  @override
  bool shouldReclip(covariant _CurvedNavBarClipper oldClipper) =>
      !geometry.sameAs(oldClipper.geometry);
}

class _CurvedNavShadowPainter extends CustomPainter {
  const _CurvedNavShadowPainter({required this.geometry});

  final _CurvedNavGeometry geometry;

  @override
  void paint(Canvas canvas, Size size) {
    final path = geometry.buildPath();
    canvas.drawShadow(
      path,
      AppColors.accentDark.withValues(alpha: 0.24),
      18,
      false,
    );
  }

  @override
  bool shouldRepaint(covariant _CurvedNavShadowPainter oldDelegate) =>
      !geometry.sameAs(oldDelegate.geometry);
}

class _CurvedNavGlassPainter extends CustomPainter {
  const _CurvedNavGlassPainter({required this.geometry});

  final _CurvedNavGeometry geometry;

  @override
  void paint(Canvas canvas, Size size) {
    final path = geometry.buildPath();
    final rect = Rect.fromLTRB(
      geometry.barLeft,
      geometry.barTop,
      geometry.barRight,
      geometry.barBottom,
    );

    // Translucent frosted liquid-glass fill
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.84),
          Colors.white.withValues(alpha: 0.68),
          AppColors.accentSoft.withValues(alpha: 0.64),
        ],
      ).createShader(rect);
    canvas.drawPath(path, fillPaint);

    // Specular luminous rim highlight along the curved glass edge
    final rimPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.96),
          AppColors.glassTint.withValues(alpha: 0.55),
        ],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawPath(path, rimPaint);
  }

  @override
  bool shouldRepaint(covariant _CurvedNavGlassPainter oldDelegate) =>
      !geometry.sameAs(oldDelegate.geometry);
}
