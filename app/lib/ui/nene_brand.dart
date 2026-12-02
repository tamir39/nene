import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Nene identity, neutral controls, transaction emphasis and status colors.
abstract final class NeneColors {
  static const brandTeal = Color(0xFF4C929E);
  static const brandApricot = Color(0xFFF6C9A5);
  static const brandDeep = Color(0xFF154B53);
  static const brandTint = Color(0xFFEEF6F6);
  static const selectedTint = Color(0xFFE4F0EF);
  static const ink = Color(0xFF1D2526);
  static const muted = Color(0xFF526062);
  static const surface = Colors.white;
  static const canvas = Color(0xFFF3F6F6);
  static const surfaceSubtle = Color(0xFFEBF0F0);
  static const line = Color(0xFFDDE5E5);
  static const border = Color(0xFFD1D1D1);
  static const fieldBorder = Color(0xFF747474);
  static const disabledSurface = Color(0xFFE8E8E8);
  static const transaction = Color(0xFF00685F);
  static const positive = Color(0xFF1C5741);
  static const successSurface = Color(0xFFEAF4EE);
  static const warning = Color(0xFF81511B);
  static const warningSurface = Color(0xFFFFF3DF);
  static const errorSurface = Color(0xFFFBEDEC);
}

const neneFontFamily = 'BeVietnamPro';
const nenePageWidth = 520.0;

const nenePanelShadow = [
  BoxShadow(color: Color(0x10152C30), offset: Offset(0, 2), blurRadius: 4),
  BoxShadow(color: Color(0x0A152C30), offset: Offset(0, 7), blurRadius: 20),
];

/// Amounts align digit-by-digit like a statement.
const neneTabularFigures = [FontFeature.tabularFigures()];

ThemeData neneTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: NeneColors.ink,
        dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
        brightness: Brightness.light,
      ).copyWith(
        primary: NeneColors.ink,
        onPrimary: Colors.white,
        surface: NeneColors.surface,
        onSurface: NeneColors.ink,
        onSurfaceVariant: NeneColors.muted,
        primaryContainer: NeneColors.surfaceSubtle,
        onPrimaryContainer: NeneColors.ink,
        outline: NeneColors.fieldBorder,
        outlineVariant: NeneColors.line,
        error: const Color(0xFF9B3434),
      );
  final base = ThemeData(useMaterial3: true, fontFamily: neneFontFamily);
  final text = base.textTheme
      .apply(bodyColor: NeneColors.ink, displayColor: NeneColors.ink)
      .copyWith(
        headlineLarge: base.textTheme.headlineLarge?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -.9,
          height: 1.16,
          color: NeneColors.ink,
        ),
        headlineMedium: base.textTheme.headlineMedium?.copyWith(
          fontSize: 26,
          fontWeight: FontWeight.w600,
          letterSpacing: -.55,
          height: 1.19,
          color: NeneColors.ink,
        ),
        headlineSmall: base.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.3,
          color: NeneColors.ink,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontSize: 20,
          letterSpacing: -0.4,
          fontWeight: FontWeight.w500,
          color: NeneColors.ink,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          letterSpacing: 0,
          color: NeneColors.ink,
        ),
        titleSmall: base.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w500,
          letterSpacing: 0,
          color: NeneColors.ink,
        ),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(
          height: 1.42,
          letterSpacing: 0,
          color: NeneColors.ink,
        ),
        bodySmall: base.textTheme.bodySmall?.copyWith(
          height: 1.4,
          letterSpacing: 0,
          color: NeneColors.muted,
        ),
      );
  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(10),
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: neneFontFamily,
    textTheme: text,
    colorScheme: scheme,
    scaffoldBackgroundColor: NeneColors.canvas,
    appBarTheme: AppBarTheme(
      backgroundColor: NeneColors.surface,
      foregroundColor: NeneColors.ink,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: NeneColors.surface,
      ),
      scrolledUnderElevation: 0,
      shape: const Border(bottom: BorderSide(color: NeneColors.line)),
      centerTitle: false,
      titleSpacing: 20,
      titleTextStyle: text.titleMedium,
      actionsPadding: const EdgeInsetsDirectional.only(end: 8),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: NeneColors.ink,
        backgroundColor: Colors.white,
        side: const BorderSide(color: NeneColors.border),
        shape: rounded,
        textStyle: const TextStyle(
          fontFamily: neneFontFamily,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: NeneColors.ink,
        shape: rounded,
        textStyle: const TextStyle(
          fontFamily: neneFontFamily,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 64,
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: NeneColors.selectedTint,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontFamily: neneFontFamily,
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w500
              : FontWeight.w400,
          color: states.contains(WidgetState.selected)
              ? NeneColors.brandDeep
              : NeneColors.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 22,
          color: states.contains(WidgetState.selected)
              ? NeneColors.brandDeep
              : NeneColors.muted,
        ),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      side: BorderSide.none,
      shape: const StadiumBorder(),
      labelStyle: const TextStyle(
        fontFamily: neneFontFamily,
        fontWeight: FontWeight.w500,
        color: NeneColors.ink,
      ),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: NeneColors.ink,
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      minLeadingWidth: 24,
      horizontalTitleGap: 12,
    ),
    dividerTheme: const DividerThemeData(color: NeneColors.line, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: NeneColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: NeneColors.fieldBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: NeneColors.brandDeep, width: 2),
      ),
      errorMaxLines: 3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        backgroundColor: NeneColors.ink,
        foregroundColor: Colors.white,
        disabledBackgroundColor: NeneColors.disabledSurface,
        disabledForegroundColor: NeneColors.muted,
        shape: rounded,
        textStyle: const TextStyle(
          fontFamily: neneFontFamily,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: NeneColors.ink,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: NeneColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 1,
      shadowColor: const Color(0x25152C30),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: NeneColors.line),
      ),
    ),
  );
}

/// Open pocket paths match docs/ui/open-pocket-study.svg. No raster scaling
/// or third-party rendering dependency is needed for the three simple paths.
class NeneLogo extends StatelessWidget {
  const NeneLogo({super.key, this.size = 44, this.wordmark = true});
  final double size;
  final bool wordmark;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Nene',
    image: true,
    child: ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CustomPaint(size: Size.square(size), painter: const _PocketPainter()),
          if (wordmark) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'nene',
                style: TextStyle(
                  fontSize: size,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1.1,
                  height: 1,
                  color: NeneColors.brandDeep,
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Indicates an active session check with a moving pocket insert and outline.
class NeneLoadingMark extends StatefulWidget {
  const NeneLoadingMark({super.key});

  @override
  State<NeneLoadingMark> createState() => _NeneLoadingMarkState();
}

class _NeneLoadingMarkState extends State<NeneLoadingMark>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  bool _reducedMotion = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didChangeAccessibilityFeatures() => setState(_syncMotion);

  void _syncMotion() {
    _reducedMotion =
        MediaQuery.disableAnimationsOf(context) ||
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .reduceMotion;
    if (_reducedMotion) {
      _motion.reset();
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _motion,
    builder: (context, _) {
      final phase = _motion.value;
      final lift = (1 - math.cos(phase * math.pi * 2)) / 2;
      return CustomPaint(
        painter: _LoadingOutline(_reducedMotion ? null : phase),
        child: SizedBox.square(
          dimension: 116,
          child: Center(
            child: Container(
              width: 86,
              height: 86,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: NeneColors.brandTint,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Transform.translate(
                offset: Offset(0, -3 * lift),
                child: CustomPaint(
                  size: const Size.square(49),
                  painter: _PocketPainter(
                    insertOffset: const Offset(20, -7) * lift,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _LoadingOutline extends CustomPainter {
  const _LoadingOutline(this.phase);

  final double? phase;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(2),
          const Radius.circular(32),
        ),
      );
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = NeneColors.line;
    canvas.drawPath(outline, stroke);
    final progress = phase;
    if (progress == null) return;
    final path = outline.computeMetrics().single;
    final start = path.length * progress;
    final end = start + path.length * .24;
    stroke.color = NeneColors.brandDeep;
    canvas.drawPath(
      path.extractPath(start, math.min(end, path.length)),
      stroke,
    );
    if (end > path.length) {
      canvas.drawPath(path.extractPath(0, end - path.length), stroke);
    }
  }

  @override
  bool shouldRepaint(_LoadingOutline oldDelegate) => phase != oldDelegate.phase;
}

class _PocketPainter extends CustomPainter {
  const _PocketPainter({this.insertOffset = Offset.zero});

  final Offset insertOffset;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 320, size.height / 320);
    final back = Path()
      ..moveTo(8, 92)
      ..quadraticBezierTo(8, 68, 34, 61)
      ..lineTo(239, 7)
      ..quadraticBezierTo(278, -3, 278, 39)
      ..lineTo(278, 78)
      ..lineTo(155, 118)
      ..quadraticBezierTo(55, 86, 8, 92)
      ..close();
    final insert = Path()
      ..moveTo(168, 125)
      ..lineTo(282, 86)
      ..quadraticBezierTo(306, 78, 306, 102)
      ..lineTo(306, 145)
      ..quadraticBezierTo(236, 143, 168, 125)
      ..close();
    final front = Path()
      ..moveTo(4, 120)
      ..quadraticBezierTo(4, 102, 25, 107)
      ..cubicTo(98, 115, 173, 156, 302, 159)
      ..quadraticBezierTo(320, 159, 320, 181)
      ..lineTo(320, 267)
      ..quadraticBezierTo(320, 320, 269, 320)
      ..lineTo(55, 320)
      ..quadraticBezierTo(4, 320, 4, 269)
      ..close();
    final pocket = Paint()..color = NeneColors.brandTeal;
    final card = Paint()..color = NeneColors.brandApricot;
    canvas.drawPath(back, pocket);
    canvas.drawPath(insert.shift(insertOffset), card);
    canvas.drawPath(front, pocket);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PocketPainter oldDelegate) =>
      insertOffset != oldDelegate.insertOffset;
}
