import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/notification_controller.dart';

/// Wraps any widget (icon, avatar, ...) and overlays the unread
/// notification count from [NotificationController].
///
/// - [dotOnly]: show a small red dot instead of a number (for collapsed
///   sidebar header / hamburger icon).
/// - [right] / [top]: badge offset. Use 0 when a parent clips its children
///   (the sidebar header does), negative values to overhang the child.
class NotificationBadge extends StatelessWidget {
  final Widget child;
  final bool dotOnly;
  final double right;
  final double top;

  const NotificationBadge({
    super.key,
    required this.child,
    this.dotOnly = false,
    this.right = -6,
    this.top = -6,
  });

  static NotificationController ensureController() {
    return Get.isRegistered<NotificationController>()
        ? Get.find<NotificationController>()
        : Get.put(NotificationController(), permanent: true);
  }

  @override
  Widget build(BuildContext context) {
    final c = ensureController();

    return Obx(() {
      final count = c.unreadCount.value;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          child,
          if (count > 0)
            Positioned(
              right: right,
              top: top,
              child: Container(
                padding: dotOnly
                    ? EdgeInsets.zero
                    : const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                constraints: BoxConstraints(
                  minWidth: dotOnly ? 9 : 15,
                  minHeight: dotOnly ? 9 : 15,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFDC2626),
                  borderRadius: BorderRadius.circular(100),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: dotOnly
                    ? null
                    : Text(
                  count > 99 ? '99+' : '$count',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }
}