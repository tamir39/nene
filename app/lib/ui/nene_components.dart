import '../l10n/nene_language.dart';

import 'package:flutter/material.dart';

import '../data/banking_repository.dart';
import 'nene_brand.dart';

/// Field suffix that clears the whole value while preserving other controls.
class NeneClearTextButton extends StatelessWidget {
  const NeneClearTextButton({
    super.key,
    required this.controller,
    this.enabled = true,
    this.onCleared,
  });

  final TextEditingController controller;
  final bool enabled;
  final VoidCallback? onCleared;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<TextEditingValue>(
    valueListenable: controller,
    builder: (context, value, child) => !enabled || value.text.isEmpty
        ? const SizedBox.shrink()
        : IconButton(
            tooltip: context.tr('Clear text'),
            icon: const Icon(Icons.close_rounded, size: 20),
            onPressed: () {
              controller.clear();
              onCleared?.call();
            },
          ),
  );
}

class NenePageIntro extends StatelessWidget {
  const NenePageIntro({super.key, required this.title, this.description});

  final String title;
  final String? description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: theme.headlineMedium),
          ),
          if (description != null) ...[
            const SizedBox(height: 6),
            Text(
              description!,
              style: theme.bodyMedium?.copyWith(color: NeneColors.muted),
            ),
          ],
        ],
      ),
    );
  }
}

enum NeneSurfaceTone { neutral, subtle }

/// Raised content panel or recessed supporting surface.
class NeneSurface extends StatelessWidget {
  const NeneSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.tone = NeneSurfaceTone.neutral,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final NeneSurfaceTone tone;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone == NeneSurfaceTone.subtle
            ? NeneColors.surfaceSubtle
            : NeneColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: tone == NeneSurfaceTone.neutral ? nenePanelShadow : null,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Prominent success mark for completed transaction receipts.
class NeneSuccessBadge extends StatelessWidget {
  const NeneSuccessBadge({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 64,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: NeneColors.positive,
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.check_rounded, color: Colors.white, size: 36),
    ),
  );
}

/// Initials avatar used in workspace headers and the profile page.
class NeneAvatar extends StatelessWidget {
  const NeneAvatar(this.name, {super.key, this.size = 44});
  final String name;
  final double size;

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    final first = parts.first.characters.first;
    final last = parts.length > 1 ? parts.last.characters.first : '';
    return (first + last).toUpperCase();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: NeneColors.selectedTint,
        shape: BoxShape.circle,
      ),
      child: Text(
        _initials,
        style: TextStyle(
          fontSize: size * .36,
          fontWeight: FontWeight.w500,
          color: NeneColors.brandDeep,
        ),
      ),
    ),
  );
}

/// Displays a backend-formatted amount with a quieter currency suffix.
class NeneAmount extends StatelessWidget {
  const NeneAmount(
    this.label, {
    super.key,
    required this.currency,
    required this.style,
  });

  final String label;
  final String currency;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final suffix = ' $currency';
    return Text.rich(
      label.endsWith(suffix)
          ? TextSpan(
              text: label.substring(0, label.length - suffix.length),
              children: [
                TextSpan(
                  text: suffix,
                  style: TextStyle(
                    fontSize: (style.fontSize ?? 24) * .58,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0,
                  ),
                ),
              ],
            )
          : TextSpan(text: label),
      style: style,
    );
  }
}

/// Primary account balance and its visibility control.
class BalanceCard extends StatelessWidget {
  const BalanceCard({
    super.key,
    required this.account,
    required this.hidden,
    required this.onToggleHidden,
  });

  final BankAccount account;
  final bool hidden;
  final VoidCallback onToggleHidden;

  @override
  Widget build(BuildContext context) {
    const corners = BorderRadius.all(Radius.circular(20));
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(
            color: Color(0x2813383E),
            offset: Offset(0, 5),
            blurRadius: 8,
          ),
          BoxShadow(
            color: Color(0x1E15383E),
            offset: Offset(0, 13),
            blurRadius: 24,
          ),
        ],
      ),
      child: Material(
        color: NeneColors.brandDeep,
        borderRadius: corners,
        clipBehavior: Clip.antiAlias,
        child: CustomPaint(
          painter: const _PocketOutline(),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 12, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr('Available balance'),
                        style: const TextStyle(
                          color: NeneColors.brandTint,
                          fontWeight: FontWeight.w400,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: hidden
                          ? context.tr('Show balance')
                          : context.tr('Hide balance'),
                      onPressed: onToggleHidden,
                      color: NeneColors.brandTint,
                      focusColor: Colors.white24,
                      hoverColor: Colors.white12,
                      iconSize: 21,
                      icon: Icon(
                        hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Semantics(
                    label: hidden ? context.tr('Balance hidden') : null,
                    excludeSemantics: hidden,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: NeneAmount(
                        hidden
                            ? '•••••• ${account.currency}'
                            : account.balanceLabel,
                        currency: account.currency,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 38,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -1,
                          height: 1.12,
                          fontFeatures: neneTabularFigures,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Cropped outlines of the pocket and insert along the card edge.
class _PocketOutline extends CustomPainter {
  const _PocketOutline();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final card = Offset.zero & size;
    canvas.drawRect(
      card,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF12353D), NeneColors.brandDeep, Color(0xFF2A5D63)],
          stops: [0, .54, 1],
        ).createShader(card),
    );
    canvas.drawRect(
      card,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(1.05, -.92),
          radius: 1.15,
          colors: [Color(0x343EC3C2), Color(0x003EC3C2)],
        ).createShader(card),
    );

    final extent = (size.width * .43).clamp(0.0, 176.0);
    final scale = extent / 320;
    final back = Path()
      ..moveTo(8, 92)
      ..quadraticBezierTo(8, 68, 34, 61)
      ..lineTo(239, 7)
      ..quadraticBezierTo(278, -3, 278, 39)
      ..lineTo(278, 78);
    final front = Path()
      ..moveTo(4, 267)
      ..lineTo(4, 120)
      ..quadraticBezierTo(4, 102, 25, 107)
      ..cubicTo(98, 115, 173, 156, 302, 159)
      ..quadraticBezierTo(320, 159, 320, 181)
      ..lineTo(320, 267);
    final insert = Path()
      ..moveTo(168, 125)
      ..lineTo(282, 86)
      ..quadraticBezierTo(306, 78, 306, 102)
      ..lineTo(306, 145);
    final outline = Paint()
      ..color = NeneColors.brandTint.withValues(alpha: .28)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.1 / scale;
    canvas.save();
    canvas.translate(size.width - extent + 20, size.height * .32);
    canvas.scale(scale);
    canvas.drawPath(back, outline);
    canvas.drawPath(front, outline);
    outline.color = NeneColors.brandApricot.withValues(alpha: .47);
    canvas.drawPath(insert, outline);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PocketOutline oldDelegate) => false;
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final heading = Semantics(
      header: true,
      child: Text(
        text,
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(color: NeneColors.muted),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 10),
      child: trailing == null
          ? heading
          : Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [heading, trailing!],
            ),
    );
  }
}

/// A short, contextual note or link.
class NeneBanner extends StatelessWidget {
  const NeneBanner({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final linked = onTap != null;
    return Material(
      color: linked ? NeneColors.surface : NeneColors.surfaceSubtle,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: linked
            ? const BorderSide(color: NeneColors.line)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: linked
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: NeneColors.ink),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(body, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              if (linked)
                const Icon(Icons.chevron_right, color: NeneColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// One row of a grouped officer task list.
class ActionTile extends StatelessWidget {
  const ActionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.body,
    this.emphasized = false,
  });

  final IconData icon;
  final String title;
  final String? body;
  final VoidCallback? onTap;
  final bool emphasized;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    leading: SizedBox.square(
      dimension: 40,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: emphasized ? NeneColors.ink : NeneColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          icon,
          size: 21,
          color: emphasized ? Colors.white : NeneColors.ink,
        ),
      ),
    ),
    title: Text(
      title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        color: onTap == null ? NeneColors.muted : NeneColors.ink,
      ),
    ),
    subtitle: body == null
        ? null
        : Text(body!, style: Theme.of(context).textTheme.bodySmall),
    trailing: onTap == null
        ? null
        : const Icon(Icons.chevron_right, color: NeneColors.muted),
    enabled: onTap != null,
    onTap: onTap,
  );
}
