import 'package:flutter/material.dart';

const profileTeal = Color(0xFF087E8B);
const profileDark = Color(0xFF16425B);
const profileMuted = Color(0xFF527487);
const profileBackground = Color(0xFFF0F7FA);

String profileDate(DateTime? date) => date == null ? '' :
    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';

InputDecoration profileFieldDecoration(String label, {
  String? hint, Widget? suffix, String? helper, bool isRequired = false,
}) => InputDecoration(
      labelText: isRequired ? '$label *' : label,
      hintText: hint, helperText: helper,
      helperMaxLines: 3, suffixIcon: suffix,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      labelStyle: const TextStyle(color: profileMuted, fontSize: 14, fontWeight: FontWeight.w500),
      hintStyle: const TextStyle(color: profileMuted, fontSize: 15),
      contentPadding: const EdgeInsets.fromLTRB(13, 14, 13, 13),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFDCE8ED)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: profileTeal, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFD83232), width: 1.6),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFD83232), width: 2),
      ),
    );

const profileInputStyle = TextStyle(color: profileDark, fontSize: 16, fontWeight: FontWeight.w500);

class ProfileSettingsScaffold extends StatelessWidget {
  const ProfileSettingsScaffold({
    super.key, required this.title, required this.children,
    this.description, this.onSave, this.busy = false, this.saveLabel = 'Save',
  });
  final String title;
  final String? description;
  final List<Widget> children;
  final VoidCallback? onSave;
  final bool busy;
  final String saveLabel;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !busy,
      child: Scaffold(
      backgroundColor: profileBackground,
      appBar: AppBar(
        backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        foregroundColor: profileDark, centerTitle: true,
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: const BackButtonIcon(),
          onPressed: busy ? null : () => Navigator.maybePop(context),
        ),
        automaticallyImplyLeading: false,
        title: Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
        actions: [
          if (onSave != null)
            TextButton(
              onPressed: busy ? null : onSave,
              child: Text(saveLabel, style: const TextStyle(
                color: profileTeal, fontWeight: FontWeight.w700)),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 32),
          children: [
            if (busy) const Padding(
              padding: EdgeInsets.only(bottom: 12), child: LinearProgressIndicator()),
            if (description != null) Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Text(description!, style: const TextStyle(
                color: profileMuted, fontSize: 14, height: 1.5)),
            ),
            ...children,
          ],
        ),
      ),
      ),
    );
  }
}

class ProfileCard extends StatelessWidget {
  const ProfileCard({super.key, required this.child, this.padding = const EdgeInsets.all(20)});
  final Widget child;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFE1EDF1))),
    child: child,
  );
}

class ProfileFieldPicker extends StatelessWidget {
  const ProfileFieldPicker({
    super.key, required this.label, required this.value, required this.placeholder,
    required this.icon, required this.onTap, this.onClear,
  });
  final String label;
  final String value;
  final String placeholder;
  final IconData icon;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: InputDecorator(
      isEmpty: value.isEmpty,
      decoration: profileFieldDecoration(label, suffix: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onClear != null && value.isNotEmpty)
            IconButton(tooltip: 'Clear $label', onPressed: onClear,
              icon: const Icon(Icons.close, color: profileMuted, size: 19)),
          Padding(padding: const EdgeInsets.only(left: 6, right: 4),
            child: Icon(icon, color: profileTeal, size: 20)),
        ],
      )),
      child: Text(value.isEmpty ? placeholder : value,
        style: profileInputStyle.copyWith(color: value.isEmpty ? profileMuted : profileDark)),
    ),
  );
}
