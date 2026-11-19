import 'package:flutter/material.dart';

abstract final class WaypointDesign {
  static const aqua = Color(0xFFE6F3F4);
  static const pink = Color(0xFFF8D9E4);
  static const lavender = Color(0xFFECE5F8);
  static const green = Color(0xFFE4F1DC);
  static const sand = Color(0xFFF7EDC6);
  static const ink = Color(0xFF16425B);
  static const muted = Color(0xFF527487);
  static const teal = Color(0xFF087E8B);

  static const tripPlanningGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFD7EEE8),
      Color(0xFFEDF4E7),
      Color(0xFFF8F5EC),
      Color(0xFFE3F0EC),
    ],
    stops: [0, 0.36, 0.7, 1],
  );
}

class WaypointEmptyIllustration extends StatelessWidget {
  const WaypointEmptyIllustration({
    super.key, required this.icon, this.tint = WaypointDesign.aqua,
    this.accent = WaypointDesign.teal, this.size = 76,
  });
  final IconData icon;
  final Color tint, accent;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: size * 1.25, height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 0, bottom: 8,
            child: Container(
              width: 18, height: 18,
              decoration: const BoxDecoration(
                color: WaypointDesign.sand, shape: BoxShape.circle,
              ),
            ),
          ),
          Container(
            width: size * .84, height: size * .84,
            decoration: BoxDecoration(
              color: tint, borderRadius: BorderRadius.circular(22),
            ),
            child: Icon(icon, size: size * .44, color: accent),
          ),
        ],
      ),
    ),
  );
}

class WaypointEmptyState extends StatelessWidget {
  const WaypointEmptyState({
    super.key, required this.icon, required this.title,
    required this.description, this.tint = WaypointDesign.aqua,
    this.accent = WaypointDesign.teal, this.actionLabel, this.onAction,
    this.compact = false,
  });
  final IconData icon;
  final String title, description;
  final Color tint, accent;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: compact ? 12 : 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            WaypointEmptyIllustration(
              icon: icon, tint: tint, accent: accent, size: compact ? 58 : 86,
            ),
            const SizedBox(height: 12),
            Text(title, textAlign: TextAlign.center, style: TextStyle(
              color: WaypointDesign.ink, fontSize: compact ? 16 : 19,
              fontWeight: FontWeight.w800,
            )),
            const SizedBox(height: 6),
            Text(description, textAlign: TextAlign.center, style: const TextStyle(
              color: WaypointDesign.muted, fontSize: 13, height: 1.5,
            )),
            if (onAction != null && actionLabel != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    ),
  );
}

enum WaypointNoticeKind { success, error, warning, info }

SnackBar waypointNotice(String message, {
  WaypointNoticeKind kind = WaypointNoticeKind.info,
}) {
  final (background, foreground, icon) = switch (kind) {
    WaypointNoticeKind.success => (WaypointDesign.green, const Color(0xFF245B36), Icons.check_circle_outline_rounded),
    WaypointNoticeKind.error => (const Color(0xFFFCE4E5), const Color(0xFF9C3038), Icons.error_outline_rounded),
    WaypointNoticeKind.warning => (WaypointDesign.sand, const Color(0xFF77530B), Icons.warning_amber_rounded),
    WaypointNoticeKind.info => (WaypointDesign.aqua, WaypointDesign.ink, Icons.info_outline_rounded),
  };
  return SnackBar(
    backgroundColor: background,
    behavior: SnackBarBehavior.floating,
    elevation: 2,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    content: Row(
      children: [
        Icon(icon, color: foreground, size: 22),
        const SizedBox(width: 10),
        Expanded(child: Text(message, style: TextStyle(
          color: foreground, fontSize: 13, fontWeight: FontWeight.w600,
        ))),
      ],
    ),
  );
}
