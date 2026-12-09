import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

/// A pulsing grey block: the loading placeholder of the electronic-menu
/// screens (mirrors the loaded layout, no spinner).
class MenuSkeletonBlock extends HookWidget {
  const MenuSkeletonBlock({super.key, this.width, this.height = 14});

  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final controller = useAnimationController(
      duration: const Duration(milliseconds: 900),
    );
    useEffect(() {
      controller.repeat(reverse: true);
      return null;
    }, const []);
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: Color.lerp(
            Colors.grey.shade200,
            Colors.grey.shade300,
            controller.value,
          ),
          borderRadius: BorderRadius.circular(6),
        ),
      ),
    );
  }
}

/// Skeleton of the tenant section card: chip + dates row, a button row, then
/// three table rows.
class MenuSectionSkeleton extends StatelessWidget {
  const MenuSectionSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            MenuSkeletonBlock(width: 70, height: 26),
            SizedBox(width: 12),
            Expanded(child: MenuSkeletonBlock(height: 14)),
          ],
        ),
        SizedBox(height: 14),
        Row(
          children: [
            MenuSkeletonBlock(width: 90, height: 34),
            SizedBox(width: 8),
            MenuSkeletonBlock(width: 90, height: 34),
            SizedBox(width: 8),
            MenuSkeletonBlock(width: 90, height: 34),
          ],
        ),
        SizedBox(height: 16),
        MenuSkeletonBlock(height: 40),
        SizedBox(height: 8),
        MenuSkeletonBlock(height: 40),
        SizedBox(height: 8),
        MenuSkeletonBlock(height: 40),
      ],
    );
  }
}

/// Skeleton of the cross-tenant list: [rows] cards shaped like a loaded row.
class MenuListSkeleton extends StatelessWidget {
  const MenuListSkeleton({super.key, this.rows = 6});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < rows; i++)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MenuSkeletonBlock(width: 180, height: 16),
                        SizedBox(height: 8),
                        MenuSkeletonBlock(height: 12),
                      ],
                    ),
                  ),
                  SizedBox(width: 12),
                  MenuSkeletonBlock(width: 64, height: 26),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
