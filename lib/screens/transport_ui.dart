import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shared look for the Transport intelligence screens
/// (blue app bar, white rounded cards, soft-blue accents — same family as
/// the Bus Analytics screen).
class TUi {
  static const blue = Color(0xFF2563EB);
  static const blueDark = Color(0xFF1D4ED8);
  static const blueSoft = Color(0xFFDBEAFE);
  static const tint = Color(0xFFEFF6FF);
  static const bg = Color(0xFFF8FAFC);
  static const ink = Color(0xFF0F172A);
  static const mute = Color(0xFF64748B);
  static const line = Color(0xFFE2E8F0);
  static const green = Color(0xFF059669);
  static const amber = Color(0xFFD97706);
  static const rose = Color(0xFFE11D48);
  static const teal = Color(0xFF0D9488);
  static const violet = Color(0xFF7C3AED);

  static AppBar appBar(String title, {List<Widget>? actions}) => AppBar(
    backgroundColor: blue,
    foregroundColor: Colors.white,
    elevation: 0,
    centerTitle: false,
    systemOverlayStyle: SystemUiOverlayStyle.light,
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
    actions: actions,
  );

  static Widget card({required Widget child, EdgeInsets padding = const EdgeInsets.all(14), Color? color}) =>
      Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: color ?? Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: line),
          boxShadow: const [BoxShadow(color: Color(0x080F172A), blurRadius: 6, offset: Offset(0, 2))],
        ),
        child: child,
      );

  static Widget iconBadge(IconData icon, {Color color = blue, double size = 36}) => Container(
    height: size,
    width: size,
    decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(10)),
    child: Icon(icon, color: color, size: size * .52),
  );

  static Widget sectionHeader(IconData icon, String title, {String? subtitle, Color color = blue, Widget? trailing}) =>
      Row(children: [
        iconBadge(icon, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: ink)),
            if (subtitle != null)
              Text(subtitle, style: const TextStyle(fontSize: 12, color: mute, height: 1.3)),
          ]),
        ),
        if (trailing != null) trailing,
      ]);

  static Widget pill(String text, Color color, {IconData? icon}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(20)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      if (icon != null) ...[Icon(icon, size: 12, color: color), const SizedBox(width: 4)],
      Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 11)),
    ]),
  );

  static Widget statTile(String label, String value, {Color color = blue}) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(10)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 11.5, color: mute, fontWeight: FontWeight.w500)),
      const SizedBox(height: 3),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: color)),
      ),
    ]),
  );

  static Widget chip(String label, bool on, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: on,
      onSelected: (_) => onTap(),
      showCheckmark: true,
      checkmarkColor: blue,
      selectedColor: blueSoft,
      backgroundColor: Colors.white,
      side: BorderSide(color: on ? blue.withOpacity(.45) : line),
      visualDensity: VisualDensity.compact,
      labelStyle: TextStyle(color: on ? blue : ink, fontWeight: FontWeight.w600, fontSize: 12.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );

  static InputDecoration input(String label, {String? helper, IconData? icon}) => InputDecoration(
    labelText: label,
    helperText: helper,
    helperMaxLines: 2,
    prefixIcon: icon == null ? null : Icon(icon, color: blue, size: 20),
    filled: true,
    labelStyle: const TextStyle(fontSize: 13),
    helperStyle: const TextStyle(fontSize: 11.5),
    isDense: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: line)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: line)),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: blue, width: 1.5)),
  );

  static ButtonStyle primaryButton = FilledButton.styleFrom(
    backgroundColor: blue,
    foregroundColor: Colors.white,
    minimumSize: const Size.fromHeight(46),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
  );
}