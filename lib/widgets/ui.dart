import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/photo_service.dart';
import '../theme/theme_manager.dart';
import '../utils/fmt.dart';
import '../utils/loc.dart';

AppPalette get pal => ThemeManager.palette;

bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

/// App icon jaisa metallic gold (buttons, chuni hui chips).
const LinearGradient _goldGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFFF6DE9A), Color(0xFFDDB65E), Color(0xFFB8892F)],
  stops: [0, 0.5, 1],
);

/// Saari sub-screens ka saaf (flat) app bar.
PreferredSizeWidget gymAppBar(String title, {List<Widget>? actions, String? subtitle}) => AppBar(
      backgroundColor: pal.bg,
      foregroundColor: pal.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 16,
      toolbarHeight: Loc.isUrdu ? 72 : null, // Nastaliq oonchi hoti hai
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: TextStyle(color: pal.ink, fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: 0.2)),
          if (subtitle != null && subtitle.isNotEmpty)
            Text(subtitle, style: TextStyle(color: pal.muted, fontSize: 12, fontWeight: FontWeight.w500)),
        ],
      ),
      actions: actions,
    );

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

Future<bool> confirm(BuildContext context, String title, String message,
    {String? yes, bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: pal.card,
      title: Text(title, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w800)),
      content: Text(message, style: TextStyle(color: pal.muted)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(Loc.t('Cancel', 'منسوخ'))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: pal.red, foregroundColor: Colors.white) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(yes ?? Loc.t('Yes', 'ہاں')),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Gold patli line + premium chhota heading.
class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 10),
        child: Row(children: [
          Container(width: 4, height: 16, decoration: BoxDecoration(color: pal.gold, borderRadius: BorderRadius.circular(4))),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text.toUpperCase(),
                style: TextStyle(color: pal.muted, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1.4)),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

/// Saaf card (halka border, gol kone).
class PCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  const PCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color, this.borderColor});

  @override
  Widget build(BuildContext context) {
    final base = color ?? pal.card;
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: base,
        // Dark mein upar se halki roshni — card "uthe hue" lagte hain (premium depth).
        gradient: pal.isDark && color == null
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color.lerp(base, Colors.white, 0.035)!, base],
              )
            : null,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor ?? (pal.isDark ? Colors.white.withValues(alpha: 0.06) : pal.border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: pal.isDark ? 0.30 : 0.05),
            blurRadius: pal.isDark ? 18 : 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      // ListTile / InkWell ka asar card ke upar dikhe.
      child: Material(type: MaterialType.transparency, child: child),
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(borderRadius: BorderRadius.circular(18), onTap: onTap, child: box),
    );
  }
}

/// Black + gold premium header (dashboard / profile).
class HeroHeader extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const HeroHeader({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(20, 20, 20, 20)});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [pal.header, pal.header2],
          ),
          border: Border.all(color: pal.gold.withValues(alpha: 0.35)),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.30), blurRadius: 24, offset: const Offset(0, 10)),
            BoxShadow(color: pal.gold.withValues(alpha: 0.08), blurRadius: 30, spreadRadius: -6),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(children: [
            // App icon wale gold daire — halke se, kone mein.
            Positioned(
              right: -70,
              top: -90,
              child: IgnorePointer(
                child: Container(
                  width: 240,
                  height: 240,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: pal.gold.withValues(alpha: 0.16), width: 2)),
                ),
              ),
            ),
            Positioned(
              right: -40,
              top: -60,
              child: IgnorePointer(
                child: Container(
                  width: 180,
                  height: 180,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: pal.gold.withValues(alpha: 0.08), width: 1)),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.center,
                      colors: [Colors.white.withValues(alpha: 0.05), Colors.white.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
            ),
            Padding(padding: padding, child: child),
          ]),
        ),
      );
}

/// Dashboard ka number card.
class StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final Color soft;
  final String? hint;
  final VoidCallback? onTap;
  const StatCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.soft,
    this.hint,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => PCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color, size: 20),
            ),
            const Spacer(),
            if (onTap != null) Icon(Icons.chevron_right, color: pal.muted, size: 18),
          ]),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value, style: TextStyle(color: pal.ink, fontSize: 22, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: pal.muted, fontSize: 12.5)),
          if (hint != null)
            Text(hint!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w600)),
        ]),
      );
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final Color soft;
  final IconData? icon;
  const Pill(this.text, {super.key, required this.color, required this.soft, this.icon});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(30)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 13, color: color), const SizedBox(width: 4)],
          Text(text, style: TextStyle(color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
        ]),
      );
}

/// Property ki pehli tasveer (lazy) — na ho to type ka nishan.
class PropertyThumb extends StatelessWidget {
  final String propertyId;
  final String type;
  final bool hasPhoto;
  final double size;
  const PropertyThumb({super.key, required this.propertyId, required this.type, required this.hasPhoto, this.size = 74});

  static IconData iconFor(String type) => switch (type) {
        'house' => Icons.home_outlined,
        'flat' => Icons.apartment,
        'shop' => Icons.storefront_outlined,
        'commercial' => Icons.business_outlined,
        'agri' => Icons.grass,
        'plot' => Icons.crop_square,
        _ => Icons.location_city_outlined,
      };

  Widget _icon() => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: pal.goldSoft, borderRadius: BorderRadius.circular(14)),
        child: Icon(iconFor(type), color: pal.gold, size: size * 0.42),
      );

  @override
  Widget build(BuildContext context) {
    if (!hasPhoto) return _icon();
    return ValueListenableBuilder<int>(
      valueListenable: PhotoService.changes,
      builder: (context, _, __) => FutureBuilder<Uint8List?>(
        future: PhotoService.bytesFor(propertyId),
        builder: (context, snap) {
          final b = snap.data;
          if (b == null) return _icon();
          return ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.memory(b, fit: BoxFit.cover, width: size, height: size, cacheWidth: (size * 3).round(), gaplessPlayback: true),
          );
        },
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;
  const EmptyState({super.key, required this.icon, required this.title, this.subtitle, this.action});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: pal.goldSoft, shape: BoxShape.circle),
              child: Icon(icon, color: pal.gold, size: 34),
            ),
            const SizedBox(height: 14),
            Text(title, textAlign: TextAlign.center, style: TextStyle(color: pal.ink, fontSize: 16, fontWeight: FontWeight.w700)),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(subtitle!, textAlign: TextAlign.center, style: TextStyle(color: pal.muted)),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ]),
        ),
      );
}

/// Label: value ki ek line (profile / receipts).
class InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final IconData? icon;
  const InfoRow(this.label, this.value, {super.key, this.icon});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (icon != null) ...[Icon(icon, size: 18, color: pal.gold), const SizedBox(width: 10)],
          SizedBox(width: 120, child: Text(label, style: TextStyle(color: pal.muted))),
          Expanded(child: Text(value.isEmpty ? '-' : value, style: TextStyle(color: pal.ink, fontWeight: FontWeight.w600))),
        ]),
      );
}

/// Choti chips ki row (filters).
class ChoiceChips<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  const ChoiceChips({super.key, required this.options, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final o in options)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: GestureDetector(
                onTap: () => onChanged(o.$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    color: o.$1 == value ? pal.gold : pal.card,
                    gradient: o.$1 == value ? _goldGradient : null,
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: o.$1 == value ? pal.goldDark : pal.border),
                    boxShadow: o.$1 == value
                        ? [BoxShadow(color: pal.gold.withValues(alpha: 0.30), blurRadius: 10, offset: const Offset(0, 3))]
                        : null,
                  ),
                  child: Text(o.$2,
                      style: TextStyle(
                          color: o.$1 == value ? pal.onGold : pal.ink, fontWeight: FontWeight.w700, fontSize: 13)),
                ),
              ),
            ),
        ]),
      );
}

/// Bara gold button (sheets ke neeche).
class GoldButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool busy;
  const GoldButton({super.key, required this.label, this.icon, this.onPressed, this.busy = false});

  @override
  Widget build(BuildContext context) {
    final enabled = !busy && onPressed != null;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 150),
      opacity: enabled || busy ? 1 : 0.45,
      child: Container(
        width: double.infinity,
        height: 54,
        decoration: BoxDecoration(
          gradient: _goldGradient,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFF6DE9A).withValues(alpha: 0.55)),
          boxShadow: enabled ? [BoxShadow(color: pal.gold.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6))] : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: enabled ? onPressed : null,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              busy
                  ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: pal.onGold))
                  : Icon(icon ?? Icons.check, color: pal.onGold, size: 20),
              const SizedBox(width: 10),
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: pal.onGold, fontSize: 15.5, fontWeight: FontWeight.w800, letterSpacing: 0.4)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet ka dhancha (handle + title + scroll).
Future<T?> showGymSheet<T>(BuildContext context, {required String title, required Widget Function(BuildContext) builder}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: pal.card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.92, maxWidth: 640),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(color: pal.gold.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(4)),
              ),
            ),
            Text(title, style: TextStyle(color: pal.ink, fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            builder(ctx),
          ]),
        ),
      ),
    ),
  );
}

/// Tareekh chunne ka button.
class DateField extends StatelessWidget {
  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  final DateTime? first;
  final DateTime? last;
  const DateField({super.key, required this.label, required this.value, required this.onChanged, this.first, this.last});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          final d = await showDatePicker(
            context: context,
            initialDate: value,
            firstDate: first ?? DateTime(2015),
            lastDate: last ?? DateTime(2100),
          );
          if (d != null) onChanged(DateTime.utc(d.year, d.month, d.day));
        },
        child: InputDecorator(
          decoration: ThemeManager.field(label, icon: Icons.event),
          child: Text(Fmt.dateOf(value), style: TextStyle(color: pal.ink, fontWeight: FontWeight.w600)),
        ),
      );
}

/// Payment ke tareeqe.
const List<String> paymentMethods = ['Cash', 'JazzCash', 'Easypaisa', 'Bank Transfer', 'Card'];
