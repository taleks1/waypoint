import 'package:flutter/material.dart';

/// Shared confirmation design for irreversible actions and regular decisions.
/// Small screens and the on-screen keyboard are handled by a scrollable body.
class WaypointActionDialog extends StatelessWidget {
  const WaypointActionDialog({
    super.key,
    required this.title,
    required this.primaryLabel,
    required this.onConfirm,
    this.description,
    this.icon = Icons.info_outline_rounded,
    this.destructive = false,
    this.cancelLabel = 'Cancel',
    this.onCancel,
    this.children = const [],
  });

  final String title;
  final String? description;
  final IconData icon;
  final bool destructive;
  final String primaryLabel;
  final VoidCallback? onConfirm;
  final String cancelLabel;
  final VoidCallback? onCancel;
  final List<Widget> children;

  static const teal = Color(0xFF087E8B);
  static const ink = Color(0xFF16425B);
  static const muted = Color(0xFF61717D);
  static const danger = Color(0xFFDD4C30);

  @override
  Widget build(BuildContext context) {
    final accent = destructive ? danger : teal;
    final soft = destructive
        ? const Color(0xFFFFEEE7)
        : const Color(0xFFEAF5F6);
    return Dialog(
      key: const ValueKey('waypoint-action-dialog'),
      insetPadding: const EdgeInsets.symmetric(
        horizontal: 22, vertical: 20),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 410),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 46, height: 46,
                decoration: BoxDecoration(
                  color: soft,
                  borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: accent, size: 25),
              ),
              const SizedBox(height: 17),
              Text(title,
                style: const TextStyle(
                  color: ink, fontSize: 21,
                  height: 1.2, fontWeight: FontWeight.w800)),
              if (description != null && description!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(description!, style: const TextStyle(
                  color: muted, fontSize: 14, height: 1.5)),
              ],
              if (children.isNotEmpty) ...[
                const SizedBox(height: 14),
                ...children,
              ],
              const SizedBox(height: 24),
              Row(children: [
                Expanded(child: FilledButton(
                  key: const ValueKey('waypoint-dialog-cancel'),
                  onPressed: onCancel ??
                      () => Navigator.of(context).pop(),
                  style: FilledButton.styleFrom(
                    backgroundColor: soft,
                    foregroundColor: accent,
                    elevation: 0,
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13)),
                  ),
                  child: Text(cancelLabel, maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800)),
                )),
                const SizedBox(width: 11),
                Expanded(child: FilledButton(
                  key: const ValueKey('waypoint-dialog-confirm'),
                  onPressed: onConfirm,
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFFE8ECEF),
                    disabledForegroundColor: const Color(0xFF8E989E),
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13)),
                  ),
                  child: Text(primaryLabel, maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800)),
                )),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
