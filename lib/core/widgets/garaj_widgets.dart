import '../../l10n/garaj_strings.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';

import '../domain/domain.dart';
import '../theme/garaj_theme.dart';

String money(int kurus, {bool decimals = false}) => NumberFormat.currency(
  locale: 'tr_TR',
  symbol: '₺',
  decimalDigits: decimals ? 2 : 0,
).format(kurus / 100);
String kmText(int km) => GarajStrings.tr.uiKm(
  (NumberFormat.decimalPattern('tr_TR').format(km)).toString(),
);
String dateText(DateTime? date) => date == null
    ? GarajStrings.tr.uiBilgiYok
    : DateFormat('d MMM yyyy', 'tr_TR').format(date);

/// The day an instant falls on in Turkey, where reports count days. A
/// declaration at 00:30 is stored as 21:30Z the day before; its own
/// components would show that day.
String momentDateText(DateTime? moment) =>
    dateText(moment == null ? null : istanbulDate(moment));

/// Turkish capitals: i → İ and ı → I, which `toUpperCase` gets wrong.
String trUpper(String value) =>
    value.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();

/// The system "remove animations" setting turns every Garaj motion off.
bool reduceMotion(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Page sections fade in one after another when a page first appears; later
/// rebuilds keep them in place. The delay is capped so long lists stay quick.
/// It lives in the effect timeline, not [Animate.delay], so no timer lingers.
class Reveal extends StatelessWidget {
  const Reveal({super.key, required this.index, required this.child});
  final int index;
  final Widget child;
  @override
  Widget build(BuildContext context) => reduceMotion(context)
      ? child
      : child
            .animate()
            .fadeIn(
              delay: Duration(milliseconds: 40 * math.min(index, 8)),
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
            )
            .slideY(begin: .03, end: 0, curve: Curves.easeOutCubic);
}

/// The one container style. Hairline border in both themes; light adds a
/// faint shadow because white on near-white needs a second cue.
class PanelCard extends StatelessWidget {
  const PanelCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.borderColor,
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final radius = BorderRadius.circular(18);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? p.surface,
        borderRadius: radius,
        border: Border.all(color: borderColor ?? p.line),
        boxShadow: p.isDark
            ? null
            : const [
                BoxShadow(
                  color: Color(0x0F0F1A24),
                  blurRadius: 12,
                  offset: Offset(0, 2),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// A row inside a [PanelCard]: at least 56 dp tall, one tap target.
class PanelRow extends StatelessWidget {
  const PanelRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.titleStyle,
  });
  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final TextStyle? titleStyle;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style:
                          titleStyle ??
                          context.text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: context.text.bodySmall),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 12),
                // A large sum at a large text size wraps here instead of
                // pushing the row wider than the screen.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: constraints.maxWidth * 0.45,
                  ),
                  child: trailing!,
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// Rows separated by inset hairlines, the way a logbook rules its lines.
class PanelList extends StatelessWidget {
  const PanelList({super.key, required this.children, this.inset = 16});
  final List<Widget> children;
  final double inset;
  @override
  Widget build(BuildContext context) => PanelCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) Divider(indent: inset, endIndent: 0),
          children[i],
        ],
      ],
    ),
  );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 10),
    child: Row(
      children: [
        Expanded(child: Text(title, style: context.text.titleMedium)),
        if (action != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Text(action!),
          ),
      ],
    ),
  );
}

/// An icon in a tinted well; the tint says what kind of thing it is.
class ToneIcon extends StatelessWidget {
  const ToneIcon(this.icon, {super.key, required this.color, this.size = 40});
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: context.palette.soft(color),
      borderRadius: BorderRadius.circular(size * .3),
    ),
    child: Icon(icon, color: color, size: size * .5),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.onAction,
  });
  final IconData icon;
  final String title, message;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => PanelCard(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
    child: Column(
      children: [
        ToneIcon(icon, color: context.palette.accent, size: 48),
        const SizedBox(height: 14),
        Text(
          title,
          style: context.text.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),
        Text(
          message,
          textAlign: TextAlign.center,
          style: context.text.bodySmall,
        ),
        if (action != null) ...[
          const SizedBox(height: 16),
          FilledButton(onPressed: onAction, child: Text(action!)),
        ],
      ],
    ),
  );
}

/// A status in words and colour: never colour alone.
class StatusPill extends StatelessWidget {
  const StatusPill(this.label, {super.key, this.tone = Tone.accent, this.icon});
  final String label;
  final Tone tone;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = p.tone(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: tone == Tone.neutral ? p.raised : p.soft(color),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              style: context.text.labelMedium?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// A short explanation set apart from form fields.
class InfoNote extends StatelessWidget {
  const InfoNote(
    this.text, {
    super.key,
    this.icon = Icons.info_outline_rounded,
    this.tone = Tone.neutral,
  });
  final String text;
  final IconData icon;
  final Tone tone;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = p.tone(tone);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tone == Tone.neutral ? p.raised : p.soft(color),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: context.text.bodySmall?.copyWith(
                color: tone == Tone.neutral ? p.inkMuted : p.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum PlateSize { small, medium, large }

/// A Turkish number plate: white field, black border, blue TR band.
class PlateBadge extends StatelessWidget {
  const PlateBadge(this.plate, {super.key, this.size = PlateSize.medium});
  final String plate;
  final PlateSize size;
  @override
  Widget build(BuildContext context) {
    // An emblem grows a little with large text, not without limit; the
    // vehicle's name beside it carries the readable text.
    final scale = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: 1.3)
        .scale(1);
    final height =
        scale *
        switch (size) {
          PlateSize.small => 26.0,
          PlateSize.medium => 32.0,
          PlateSize.large => 42.0,
        };
    return Semantics(
      label: GarajStrings.tr.uiPlakaEtiketi(plate),
      excludeSemantics: true,
      child: Container(
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: PlateColors.body,
          borderRadius: BorderRadius.circular(height * .16),
          border: Border.all(
            color: PlateColors.ink,
            width: size == PlateSize.small ? 1.1 : 1.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // The band is a pictogram, not text to read.
            Container(
              width: height * .42,
              color: PlateColors.band,
              alignment: Alignment.bottomCenter,
              padding: EdgeInsets.only(bottom: height * .12),
              child: size == PlateSize.small
                  ? null
                  : Text(
                      'TR',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        fontFamily: GarajFonts.text,
                        fontSize: height * .25,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        height: 1,
                      ),
                    ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: height * .28),
              child: Text(
                plate.toUpperCase(),
                maxLines: 1,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontFamily: GarajFonts.numbers,
                  fontSize: height * .5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: height * .03,
                  color: PlateColors.ink,
                  height: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A label, a measurement and a caption: the cluster's secondary dials.
class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.label,
    required this.value,
    this.caption,
    this.icon,
    this.onTap,
  });
  final String label, value;
  final String? caption;
  final IconData? icon;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => PanelCard(
    padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: context.palette.inkMuted),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                trUpper(label),
                style: context.text.labelSmall?.copyWith(
                  color: context.palette.inkMuted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: context.text.displaySmall),
        ),
        if (caption != null) ...[
          const SizedBox(height: 4),
          Text(caption!, style: context.text.bodySmall),
        ],
      ],
    ),
  );
}

/// The service interval as an instrument scale: one tick per step, filled up
/// to where the car is now. The current tick stands taller as the needle.
class TickMeter extends StatelessWidget {
  const TickMeter({
    super.key,
    required this.progress,
    required this.color,
    this.height = 18,
  });
  final double progress;
  final Color color;
  final double height;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: progress.clamp(0.0, 1.0)),
      duration: reduceMotion(context)
          ? Duration.zero
          : const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (_, value, _) => SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _TickPainter(value, color, context.palette.line),
        ),
      ),
    ),
  );
}

class _TickPainter extends CustomPainter {
  _TickPainter(this.progress, this.color, this.track);
  final double progress;
  final Color color, track;
  @override
  void paint(Canvas canvas, Size size) {
    const tick = 3.0, gap = 3.2;
    final count = ((size.width + gap) / (tick + gap)).floor().clamp(8, 64);
    final step = (size.width - tick) / (count - 1);
    final filled = (progress * count).round().clamp(0, count);
    for (var i = 0; i < count; i++) {
      final needle = i == filled - 1 && filled < count;
      final h = needle ? size.height : size.height * .64;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * step, (size.height - h) / 2, tick, h),
          const Radius.circular(1.5),
        ),
        Paint()..color = i < filled ? color : track,
      );
    }
  }

  @override
  bool shouldRepaint(_TickPainter old) =>
      old.progress != progress || old.color != color || old.track != track;
}

class ExpenseDonut extends StatelessWidget {
  const ExpenseDonut({
    super.key,
    required this.values,
    required this.total,
    required this.labels,
    this.colors,
    this.size = 200,
    this.showTotal = true,
  });
  final List<int> values;
  final List<String> labels;
  final List<Color>? colors;
  final int total;
  final double size;

  /// Off where the total already stands in large type beside the chart.
  final bool showTotal;
  @override
  Widget build(BuildContext context) => Semantics(
    // Its own node: the chart is read as one sentence, not merged with the
    // headings around it.
    container: true,
    label: GarajStrings.tr.uiToplamHarcama(
      (money(total)).toString(),
      (List.generate(
        values.length,
        (i) => GarajStrings.tr.uiText2(
          (labels[i]).toString(),
          (money(values[i])).toString(),
        ),
      ).join(', ')).toString(),
    ),
    child: SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // A new period's values replay the fill instead of jumping.
          TweenAnimationBuilder<double>(
            key: ValueKey(Object.hashAll(values)),
            tween: Tween(begin: 0, end: 1),
            duration: reduceMotion(context)
                ? Duration.zero
                : const Duration(milliseconds: 750),
            curve: Curves.easeOutCubic,
            builder: (_, reveal, _) => CustomPaint(
              size: Size.square(size),
              painter: _DonutPainter(
                values,
                colors ?? context.palette.categories,
                reveal,
                context.palette.raised,
                size * .1,
              ),
            ),
          ),
          if (showTotal)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: size * .2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    GarajStrings.tr.uiToplamHarcama2,
                    textAlign: TextAlign.center,
                    style: context.text.labelSmall?.copyWith(
                      color: context.palette.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(money(total), style: context.text.displaySmall),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.values, this.colors, this.reveal, this.track, this.width);
  final List<int> values;
  final List<Color> colors;
  final Color track;
  final double width;

  /// Share of the full circle drawn so far, 0–1, clockwise from the top.
  final double reveal;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.width / 2 - width / 2,
    );
    final ring = Paint()
      ..strokeWidth = width
      ..style = PaintingStyle.stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, ring..color = track);
    final total = values.fold(0, (a, b) => a + b);
    if (total <= 0) return;
    var start = -math.pi / 2;
    final end = start + math.pi * 2 * reveal;
    for (var i = 0; i < values.length; i++) {
      if (values[i] <= 0) continue;
      final sweep = math.min(math.pi * 2 * values[i] / total, end - start);
      if (sweep <= 0) break;
      canvas.drawArc(
        rect,
        start + .02,
        math.max(.001, sweep - .04),
        false,
        Paint()
          ..color = colors[i % colors.length]
          ..strokeWidth = width
          ..strokeCap = StrokeCap.butt
          ..style = PaintingStyle.stroke,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => true;
}

/// A side view drawn from the theme, so it sits right on either canvas.
class CarIllustration extends StatelessWidget {
  const CarIllustration({super.key, this.height = 120});
  final double height;
  @override
  Widget build(BuildContext context) => Semantics(
    label: GarajStrings.tr.uiAracSilueti,
    child: SizedBox(
      height: height,
      width: height * 300 / 130,
      child: CustomPaint(painter: _CarPainter(context.palette)),
    ),
  );
}

class _CarPainter extends CustomPainter {
  _CarPainter(this.p);
  final GarajPalette p;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 300, size.height / 130);
    final edge = Color.lerp(p.line, p.inkMuted, .45)!;
    final tire = p.isDark ? const Color(0xFF07090A) : const Color(0xFF1A1F24);
    canvas.drawOval(
      const Rect.fromLTWH(26, 104, 250, 10),
      Paint()
        ..color = Colors.black.withValues(alpha: p.isDark ? .55 : .14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    final body = Path()
      ..moveTo(19, 88)
      ..lineTo(28, 68)
      ..lineTo(79, 58)
      ..lineTo(111, 29)
      ..quadraticBezierTo(133, 20, 186, 28)
      ..lineTo(222, 57)
      ..lineTo(271, 67)
      ..quadraticBezierTo(285, 70, 285, 88)
      ..lineTo(279, 102)
      ..lineTo(25, 102)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [p.raised, Color.lerp(p.raised, p.line, .7)!],
        ).createShader(const Rect.fromLTWH(0, 25, 300, 80)),
    );
    canvas.drawPath(
      body,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    final glass = Path()
      ..moveTo(89, 56)
      ..lineTo(117, 33)
      ..quadraticBezierTo(135, 27, 181, 33)
      ..lineTo(209, 56)
      ..close();
    canvas.drawPath(
      glass,
      Paint()..color = p.isDark ? p.canvas : const Color(0xFF2B3440),
    );
    canvas.drawLine(
      const Offset(155, 31),
      const Offset(158, 57),
      Paint()
        ..color = edge
        ..strokeWidth = 3,
    );
    canvas.drawLine(
      const Offset(25, 79),
      const Offset(66, 77),
      Paint()
        ..color = p.accent
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      const Offset(256, 77),
      const Offset(279, 79),
      Paint()
        ..color = p.danger
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      const Offset(102, 79),
      const Offset(212, 79),
      Paint()
        ..color = edge
        ..strokeWidth = .8,
    );
    for (final x in [74.0, 235.0]) {
      canvas.drawCircle(Offset(x, 99), 20, Paint()..color = tire);
      canvas.drawCircle(Offset(x, 99), 11.5, Paint()..color = p.inkMuted);
      canvas.drawCircle(
        Offset(x, 99),
        7,
        Paint()..color = Color.lerp(p.inkMuted, tire, .55)!,
      );
      for (var i = 0; i < 5; i++) {
        final a = math.pi * 2 * i / 5;
        canvas.drawLine(
          Offset(x, 99),
          Offset(x + 10 * math.cos(a), 99 + 10 * math.sin(a)),
          Paint()
            ..color = p.inkMuted
            ..strokeWidth = 2,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CarPainter old) => old.p != p;
}

Future<bool> confirmDelete(
  BuildContext context, {
  String? title,
  String? message,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title ?? GarajStrings.tr.uiDeleteRecordQuestion),
        content: Text(message ?? GarajStrings.tr.uiDeleteIrreversible),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(GarajStrings.tr.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: context.palette.danger,
            ),
            child: Text(GarajStrings.tr.uiSil),
          ),
        ],
      ),
    ) ??
    false;

void notify(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
