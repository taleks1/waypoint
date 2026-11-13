import 'package:flutter/material.dart';

/// Shared, keyboard-aware layout for Add expense and Edit expense.
class ExpenseEditorFrame extends StatelessWidget {
  const ExpenseEditorFrame({
    super.key,
    required this.title,
    required this.subtitle,
    required this.saveLabel,
    required this.saving,
    required this.onSave,
    required this.onClose,
    required this.children,
  });

  final String title;
  final String subtitle;
  final String saveLabel;
  final bool saving;
  final VoidCallback onSave;
  final VoidCallback onClose;
  final List<Widget> children;

  static const _teal = Color(0xFF087E8B);
  static const _dark = Color(0xFF16425B);
  static const _muted = Color(0xFF527487);
  static const _background = Color(0xFFF0F7FA);
  static const _border = Color(0xFFE0EBEF);

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.88,
        child: Material(
          color: _background,
          child: Column(
            children: [
              Material(
                color: Colors.white,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 12, 14),
                  child: Row(
                    children: [
                      Container(
                        width: 43, height: 43,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD7EDF1),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(Icons.receipt_long_outlined,
                          color: _teal, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: const TextStyle(
                              color: _dark, fontSize: 21, fontWeight: FontWeight.w800,
                            )),
                            const SizedBox(height: 3),
                            Text(subtitle, style: const TextStyle(
                              color: _muted, fontSize: 12,
                            )),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: saving ? null : onClose,
                        icon: const Icon(Icons.close_rounded, color: _muted),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1, color: _border),
              Expanded(
                child: ListView(
                  key: const Key('expense-editor-scroll'),
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
                  children: children,
                ),
              ),
              Material(
                color: Colors.white,
                child: SafeArea(
                  top: false,
                  minimum: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        key: const Key('expense-editor-save'),
                        onPressed: saving ? null : onSave,
                        style: FilledButton.styleFrom(
                          backgroundColor: _teal,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                        child: saving
                            ? const SizedBox(width: 20, height: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2,
                                ))
                            : Text(saveLabel, style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w800,
                              )),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
