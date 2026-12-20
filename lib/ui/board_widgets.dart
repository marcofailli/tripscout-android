import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/engine.dart';
import 'format.dart';
import 'spacing.dart';
import 'strings.dart';
import 'theme.dart';

const List<FontFeature> tabular = [FontFeature.tabularFigures()];

/// Scaffold comune: margini 20, testata sotto l'area di stato, contenuto che
/// scorre e, se serve, spinge l'azione in fondo con uno Spacer.
class BoardScaffold extends StatelessWidget {
  const BoardScaffold({super.key, required this.child, this.onRefresh});

  final Widget child;
  final RefreshCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final media = MediaQuery.of(context);
    final top = media.viewPadding.top + s12;
    final bottom = media.viewPadding.bottom + s24;
    final overlay = Theme.of(context).brightness == Brightness.dark
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: colors.surface,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final minHeight = (constraints.maxHeight - top - bottom).clamp(
              0.0,
              double.infinity,
            );
            final scroll = SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                screenMargin,
                top,
                screenMargin,
                bottom,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: minHeight),
                child: IntrinsicHeight(child: child),
              ),
            );
            if (onRefresh == null) return scroll;
            return RefreshIndicator(
              color: colors.primary,
              backgroundColor: colors.surfaceRaised,
              onRefresh: onRefresh!,
              child: scroll,
            );
          },
        ),
      ),
    );
  }
}

/// Testata: «Tripscout» in Fraunces e, a destra, un'azione.
class BoardTopBar extends StatelessWidget {
  const BoardTopBar({super.key, this.trailing, this.onSettings});

  final Widget? trailing;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return SizedBox(
      height: 48,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Tripscout',
            style: TextStyle(
              fontFamily: 'Fraunces',
              fontSize: 19.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 19.5 * -0.012,
              color: colors.onSurface,
              height: 1.1,
            ),
          ),
          if (trailing != null)
            trailing!
          else
            Transform.translate(
              offset: const Offset(12, 0),
              child: BoardIconButton(
                key: const Key('open-settings'),
                icon: Icons.tune_rounded,
                label: tr('settings'),
                onTap: onSettings,
              ),
            ),
        ],
      ),
    );
  }
}

class BoardIconButton extends StatelessWidget {
  const BoardIconButton({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.iconSize = 22,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Icon(icon, size: iconSize, color: colors.onSurfaceMuted),
            ),
          ),
        ),
      ),
    );
  }
}

/// Puntini-scia: fissi come motivo grafico, animati durante la ricerca.
class TrailDots extends StatefulWidget {
  const TrailDots({
    super.key,
    this.count = 4,
    this.animate = false,
    this.color,
  });

  final int count;
  final bool animate;
  final Color? color;

  @override
  State<TrailDots> createState() => _TrailDotsState();
}

class _TrailDotsState extends State<TrailDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant TrailDots oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final tint = widget.color ?? colors.primary;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final animate = widget.animate && !reduce;
    final staticOpacity = <double>[1, 0.72, 0.48, 0.28];
    Widget dot(int i, double opacity, double dy) {
      final size = i == 1 ? 10.0 : 7.0;
      return Transform.translate(
        offset: Offset(0, dy),
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(shape: BoxShape.circle, color: tint),
          ),
        ),
      );
    }

    if (!animate) {
      return ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < widget.count; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              dot(i, i < staticOpacity.length ? staticOpacity[i] : 0.28, 0),
            ],
          ],
        ),
      );
    }
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < widget.count; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Builder(
                  builder: (_) {
                    final delay = (i * 120) / 1500.0;
                    final phase = (_controller.value - delay) % 1.0;
                    double opacity;
                    double dy;
                    if (phase < 0.42) {
                      final t = phase / 0.42;
                      opacity = 0.2 + 0.8 * t;
                      dy = -2 * t;
                    } else {
                      final t = (phase - 0.42) / 0.58;
                      opacity = 1 - 0.8 * t;
                      dy = -2 * (1 - t);
                    }
                    return dot(i, opacity, dy);
                  },
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Prezzo grande: Inter 700 tabulare, euro piccolo in alto.
class PriceText extends StatelessWidget {
  const PriceText({
    super.key,
    required this.amount,
    required this.fontSize,
    required this.color,
    this.semanticsSuffix = ' €',
  });

  final double amount;
  final double fontSize;
  final Color color;
  final String semanticsSuffix;

  @override
  Widget build(BuildContext context) {
    final value = amount.round().toString();
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: value,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              letterSpacing: fontSize * -0.035,
              height: 1,
              color: color,
              fontFeatures: tabular,
            ),
          ),
          TextSpan(
            text: ' €',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: fontSize * 0.44,
              fontWeight: FontWeight.w600,
              letterSpacing: 0,
              height: 1,
              color: color,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
      semanticsLabel: '$value$semanticsSuffix',
    );
  }
}

class BoardButton extends StatelessWidget {
  const BoardButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return _BoardTapButton(
      label: label,
      icon: icon,
      onPressed: onPressed,
      visualHeight: 56,
      radius: rL,
      background: onPressed == null ? colors.surfaceSunken : colors.primary,
      foreground: onPressed == null ? colors.onSurfaceFaint : colors.onPrimary,
      iconColor: onPressed == null ? colors.onSurfaceFaint : colors.onPrimary,
      pressed: colors.primaryPressed,
      fontSize: 16,
      border: null,
      tooltip: null,
    );
  }
}

class TonalButton extends StatelessWidget {
  const TonalButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return _BoardTapButton(
      label: label,
      icon: icon,
      onPressed: onPressed,
      visualHeight: 50,
      radius: rL,
      background: onPressed == null
          ? colors.surfaceSunken
          : colors.surfaceSunken,
      foreground: onPressed == null ? colors.onSurfaceFaint : colors.onSurface,
      iconColor: colors.onSurfaceMuted,
      pressed: colors.outlineVariant,
      fontSize: 15,
      border: null,
      tooltip: null,
    );
  }
}

class SmallButton extends StatelessWidget {
  const SmallButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return _BoardTapButton(
      label: label,
      icon: icon,
      onPressed: onPressed,
      visualHeight: 42,
      outerPadding: 3,
      radius: rM,
      background: Colors.transparent,
      foreground: onPressed == null ? colors.onSurfaceFaint : colors.onSurface,
      iconColor: colors.onSurfaceMuted,
      pressed: colors.primaryContainer,
      fontSize: 13.5,
      border: Border.all(
        color: onPressed == null ? colors.outlineVariant : colors.outline,
      ),
      tooltip: null,
    );
  }
}

class QuietButton extends StatelessWidget {
  const QuietButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.alignStart = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool alignStart;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(rS),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          highlightColor: colors.primaryContainer,
          splashColor: colors.primaryContainer,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: alignStart ? 0 : s8,
                vertical: s8,
              ),
              child: Align(
                alignment: alignStart ? Alignment.centerLeft : Alignment.center,
                widthFactor: alignStart ? null : 1,
                child: Text(
                  label,
                  textAlign: alignStart ? TextAlign.left : TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: onPressed == null
                        ? colors.onSurfaceFaint
                        : colors.primary,
                    height: 1.25,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BoardTapButton extends StatelessWidget {
  const _BoardTapButton({
    required this.label,
    required this.onPressed,
    required this.visualHeight,
    required this.radius,
    required this.background,
    required this.foreground,
    required this.iconColor,
    required this.pressed,
    required this.fontSize,
    required this.border,
    required this.tooltip,
    this.icon,
    this.outerPadding = 0,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double visualHeight;
  final double radius;
  final Color background;
  final Color foreground;
  final Color iconColor;
  final Color pressed;
  final double fontSize;
  final Border? border;
  final String? tooltip;
  final double outerPadding;

  @override
  Widget build(BuildContext context) {
    final child = Semantics(
      button: true,
      enabled: onPressed != null,
      child: Material(
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: border == null
              ? BorderSide.none
              : BorderSide(color: border!.top.color, width: border!.top.width),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          highlightColor: pressed,
          splashColor: pressed,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: visualHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.max,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: fontSize + 3, color: iconColor),
                    const SizedBox(width: 9),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: fontSize,
                        fontWeight: FontWeight.w600,
                        color: foreground,
                        height: 1.2,
                        letterSpacing: fontSize * -0.005,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final wrapped = outerPadding > 0
        ? Padding(
            padding: EdgeInsets.symmetric(vertical: outerPadding),
            child: child,
          )
        : child;
    return tooltip == null
        ? wrapped
        : Tooltip(message: tooltip!, child: wrapped);
  }
}

/// Interruttore disegnato a mano (52×32) come nel design.
class BoardSwitch extends StatelessWidget {
  const BoardSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final duration = reduce ? Duration.zero : motionBase;
    return Semantics(
      toggled: value,
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: SizedBox(
          width: 56,
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: duration,
              curve: easeStandard,
              width: 52,
              height: 32,
              decoration: BoxDecoration(
                color: value ? colors.primary : colors.surfaceSunken,
                borderRadius: BorderRadius.circular(rFull),
                border: Border.all(
                  color: value ? colors.primary : colors.outline,
                  width: 1.5,
                ),
              ),
              child: AnimatedAlign(
                duration: duration,
                curve: easeStandard,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4.5),
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: value ? colors.onPrimary : colors.onSurfaceFaint,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RichSwitchRow extends StatelessWidget {
  const RichSwitchRow({
    super.key,
    required this.title,
    required this.hint,
    required this.value,
    required this.onChanged,
    this.switchKey,
  });

  final String title;
  final String hint;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Key? switchKey;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: colors.onSurface,
                  height: 1.25,
                  letterSpacing: -0.075,
                ),
              ),
              const SizedBox(height: 2),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 250),
                child: Text(
                  hint,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    height: 1.35,
                    color: colors.onSurfaceMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: s12),
        BoardSwitch(
          key: switchKey,
          value: value,
          label: title,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

/// Riga del foglio: icona + titolo + sottotitolo, 56 dp minimi.
class SuggestRow extends StatelessWidget {
  const SuggestRow({
    super.key,
    required this.title,
    this.sub,
    required this.onTap,
    this.icon = Icons.chevron_right_rounded,
    this.showTopBorder = true,
    this.showBottomBorder = false,
  });

  final String title;
  final String? sub;
  final VoidCallback onTap;
  final IconData icon;
  final bool showTopBorder;
  final bool showBottomBorder;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      button: true,
      label: sub == null ? title : '$title. $sub',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(rS),
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(vertical: s12),
          decoration: BoxDecoration(
            border: Border(
              top: showTopBorder
                  ? BorderSide(color: colors.outlineVariant)
                  : BorderSide.none,
              bottom: showBottomBorder
                  ? BorderSide(color: colors.outlineVariant)
                  : BorderSide.none,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: colors.onSurface,
                        height: 1.3,
                      ),
                    ),
                    if (sub != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        sub!,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: colors.onSurfaceMuted,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: s12),
              Icon(icon, size: 16, color: colors.onSurfaceFaint),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pezzo di frase toccabile con sottolineatura punteggiata.
class SlotWord extends StatelessWidget {
  const SlotWord({
    super.key,
    required this.text,
    required this.style,
    required this.onTap,
    this.semanticsLabel,
  });

  final String text;
  final TextStyle style;
  final VoidCallback onTap;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      button: true,
      label: semanticsLabel ?? text,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(4),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          highlightColor: colors.primaryContainer.withValues(alpha: 0.6),
          splashColor: colors.primaryContainer.withValues(alpha: 0.6),
          child: CustomPaint(
            painter: _DottedUnderlinePainter(colors.primary),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 2),
              child: Text(text, style: style),
            ),
          ),
        ),
      ),
    );
  }
}

class _DottedUnderlinePainter extends CustomPainter {
  _DottedUnderlinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const dash = 2.0;
    const gap = 3.0;
    final y = size.height - 1;
    for (double x = 0; x < size.width; x += dash + gap) {
      canvas.drawLine(
        Offset(x, y),
        Offset((x + dash).clamp(0, size.width), y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DottedUnderlinePainter old) =>
      old.color != color;
}

/// Etichetta piccola in alto alle sezioni.
class Kicker extends StatelessWidget {
  const Kicker(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Text(
      text,
      style: TextStyle(
        fontFamily: 'Inter',
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.125,
        color: colors.onSurfaceMuted,
        height: 1.2,
      ),
    );
  }
}

/// Lastra di testa: la scelta più economica.
class BoardHero extends StatelessWidget {
  const BoardHero({super.key, required this.option, required this.onTap});

  final TripOption option;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final city = option.destination.city;
    final total = option.total.round();
    final carrier = carrierOf(option);
    final meta = [
      rangeShort(option.depart, option.ret),
      nightsText(option.nights),
      tr('from_airport', [option.originAirport]),
      if (carrier.isNotEmpty) carrier,
    ].join(' · ');
    final colorStyle = TextStyle(
      fontFamily: 'Inter',
      fontSize: 11.5,
      color: colors.onHeroMuted,
      letterSpacing: 0.115,
      height: 1.2,
    );
    final valueStyle = TextStyle(
      fontFamily: 'Inter',
      fontSize: 15,
      fontWeight: FontWeight.w600,
      color: colors.onHero,
      height: 1.2,
      fontFeatures: tabular,
    );
    return Semantics(
      button: true,
      label: tr('hero_semantics', [city, total]),
      child: ExcludeSemantics(
        child: Material(
          color: colors.heroSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: colors.heroOutline),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('cheapest'),
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.125,
                      color: colors.heroAction,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    city,
                    style: TextStyle(
                      fontFamily: 'Fraunces',
                      fontSize: 36,
                      fontWeight: FontWeight.w600,
                      height: 1.04,
                      letterSpacing: 36 * -0.014,
                      color: colors.onHero,
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      PriceText(
                        amount: option.total,
                        fontSize: 56,
                        color: colors.heroPrice,
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          tr('all_in'),
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            color: colors.onHeroMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    meta,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      color: colors.onHeroMuted,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(height: 1, color: colors.heroOutline),
                  const SizedBox(height: 11),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr('flight'), style: colorStyle),
                            const SizedBox(height: 1),
                            Text(
                              '${option.flight.round()} €',
                              style: valueStyle,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr('stay'), style: colorStyle),
                            const SizedBox(height: 1),
                            Text('${option.stay.round()} €', style: valueStyle),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr('transfers_label'), style: colorStyle),
                            const SizedBox(height: 1),
                            Text(
                              '${(option.access + option.transfer).round()} €',
                              style: valueStyle,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          tr('see_trip'),
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: colors.heroAction,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: colors.heroAction,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Riga numerata della classifica, con scala del prezzo.
class RankRow extends StatelessWidget {
  const RankRow({
    super.key,
    required this.rank,
    required this.option,
    required this.ratio,
    required this.onTap,
    this.ghost = false,
  });

  final int rank;
  final TripOption option;
  final double ratio;
  final VoidCallback onTap;
  final bool ghost;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final city = option.destination.city;
    final carrier = carrierOf(option);
    final sub = [
      tr('from_airport', [option.originAirport]),
      if (carrier.isNotEmpty) carrier,
    ].join(' · ');
    if (ghost) {
      return Semantics(
        button: true,
        label: tr('rank_semantics', [
          rank,
          city,
          option.total.round(),
          option.originAirport,
          carrier,
        ]),
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: colors.outlineVariant),
                bottom: BorderSide(color: colors.outlineVariant),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        city,
                        style: TextStyle(
                          fontFamily: 'Fraunces',
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 20 * -0.008,
                          color: colors.onSurface,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        sub,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: colors.onSurfaceMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: s12),
                Text(
                  '${option.total.round()} €',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 19 * -0.02,
                    color: colors.price,
                    fontFeatures: tabular,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final style = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: tr('rank_semantics', [
        rank,
        city,
        option.total.round(),
        option.originAirport,
        carrier,
      ]),
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.only(top: 10, bottom: 9),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.outlineVariant)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 22,
                child: Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    '$rank',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceFaint,
                      fontFeatures: tabular,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      city,
                      style: style.titleMedium?.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      sub,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12.5,
                        color: colors.onSurfaceMuted,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 7),
                    ExcludeSemantics(child: PriceLadder(ratio: ratio)),
                  ],
                ),
              ),
              const SizedBox(width: s8),
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Text(
                  '${option.total.round()} €',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 22 * -0.03,
                    color: colors.price,
                    fontFeatures: tabular,
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: colors.onSurfaceFaint,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PriceLadder extends StatelessWidget {
  const PriceLadder({super.key, required this.ratio});

  final double ratio;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return SizedBox(
      height: 3,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceSunken,
          borderRadius: BorderRadius.circular(rFull),
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: ratio.clamp(0.0, 1.0),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.price.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(rFull),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ListHead extends StatelessWidget {
  const ListHead({super.key, required this.left, required this.right});

  final String left;
  final String right;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              left,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.125,
                color: colors.onSurfaceMuted,
              ),
            ),
          ),
          Text(
            right,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 12,
              color: colors.onSurfaceFaint,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );
  }
}

class BreakdownRow extends StatelessWidget {
  const BreakdownRow({
    super.key,
    required this.label,
    this.sub,
    this.extra,
    required this.amount,
    this.total = false,
  });

  final String label;
  final String? sub;
  final String? extra;
  final double amount;
  final bool total;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: EdgeInsets.only(top: total ? 12 : 7, bottom: total ? 2 : 7),
      decoration: BoxDecoration(
        border: total
            ? null
            : Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14.5,
                    fontWeight: total ? FontWeight.w600 : FontWeight.w500,
                    letterSpacing: 14.5 * -0.005,
                    color: colors.onSurface,
                    height: 1.3,
                  ),
                ),
                if (sub != null) ...[
                  const SizedBox(height: 1),
                  Text(
                    sub!,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: colors.onSurfaceMuted,
                      height: 1.35,
                    ),
                  ),
                ],
                if (extra != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    extra!,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: colors.onSurfaceMuted,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 14),
          Text(
            '${amount.round()} €',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: total ? 19 : 15,
              fontWeight: total ? FontWeight.w700 : FontWeight.w600,
              color: total ? colors.price : colors.onSurface,
              letterSpacing: total ? 19 * -0.02 : 0,
              fontFeatures: tabular,
            ),
          ),
        ],
      ),
    );
  }
}

class NoteBanner extends StatelessWidget {
  const NoteBanner({super.key, required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: colors.surfaceSunken,
        borderRadius: BorderRadius.circular(rM),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Icons.info_outline_rounded,
              size: 17,
              color: colors.onSurfaceMuted,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12.5,
                  height: 1.42,
                  color: colors.onSurfaceMuted,
                ),
                children: [
                  TextSpan(
                    text: '$title ',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                  TextSpan(text: body),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class LoadingStep extends StatelessWidget {
  const LoadingStep({
    super.key,
    required this.state,
    required this.title,
    this.sub,
  });

  /// 'done', 'doing' o 'todo'.
  final String state;
  final String title;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final done = state == 'done';
    final doing = state == 'doing';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 20,
          height: 20,
          child: Center(
            child: done
                ? Icon(Icons.check_rounded, size: 18, color: colors.primary)
                : doing
                ? SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.primary,
                      backgroundColor: colors.primaryContainer,
                    ),
                  )
                : Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: colors.onSurfaceFaint,
                        width: 1.6,
                      ),
                    ),
                  ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                height: 1.4,
                color: doing ? colors.onSurface : colors.onSurfaceMuted,
              ),
              children: [
                TextSpan(
                  text: title,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
                if (sub != null && sub!.isNotEmpty)
                  TextSpan(
                    text: '\n$sub',
                    style: TextStyle(color: colors.onSurfaceMuted),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class SkeletonRow extends StatefulWidget {
  const SkeletonRow({super.key});

  @override
  State<SkeletonRow> createState() => _SkeletonRowState();
}

class _SkeletonRowState extends State<SkeletonRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final reduce = MediaQuery.disableAnimationsOf(context);
    Widget bar(String width, double height) => Container(
      width: width == 'inf' ? double.infinity : double.parse(width),
      height: height,
      decoration: BoxDecoration(
        color: colors.outlineVariant,
        borderRadius: BorderRadius.circular(6),
      ),
    );
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          SizedBox(width: 22, child: bar('14', 10)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FractionallySizedBox(widthFactor: 0.55, child: bar('inf', 15)),
                const SizedBox(height: 8),
                FractionallySizedBox(widthFactor: 0.35, child: bar('inf', 10)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 54, child: bar('54', 18)),
        ],
      ),
    );
    if (reduce) {
      return Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: colors.outlineVariant)),
        ),
        child: content,
      );
    }
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) {
              final dx = (_controller.value * 2 - 1) * bounds.width;
              return LinearGradient(
                begin: Alignment(-1, 0),
                end: Alignment(1, 0),
                colors: [
                  colors.outlineVariant,
                  colors.outlineVariant.withValues(alpha: 0.5),
                  colors.outlineVariant,
                ],
                stops: const [0.35, 0.5, 0.65],
                transform: _SlidingGradientTransform(dx),
              ).createShader(bounds);
            },
            child: child,
          );
        },
        child: content,
      ),
    );
  }
}

class _SlidingGradientTransform extends GradientTransform {
  const _SlidingGradientTransform(this.dx);

  final double dx;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(dx, 0, 0);
}

class SegmentedSetting extends StatelessWidget {
  const SegmentedSetting({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  final List<({String value, String label, Key key})> segments;
  final String selected;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceSunken,
        borderRadius: BorderRadius.circular(rFull),
      ),
      child: Row(
        children: [
          for (final segment in segments)
            Expanded(
              child: Semantics(
                button: true,
                inMutuallyExclusiveGroup: true,
                selected: segment.value == selected,
                label: segment.label,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 2,
                    horizontal: 1,
                  ),
                  child: Material(
                    color: segment.value == selected
                        ? colors.surfaceRaised
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(rFull),
                    elevation: segment.value == selected && !dark ? 1 : 0,
                    shadowColor: Colors.black.withValues(alpha: 0.12),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: segment.key,
                      onTap: () => onChanged(segment.value),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 42),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 8,
                            ),
                            child: Text(
                              segment.label,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 14,
                                fontWeight: segment.value == selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: segment.value == selected
                                    ? colors.onSurface
                                    : colors.onSurfaceMuted,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class StateBlock extends StatelessWidget {
  const StateBlock({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.error = false,
    this.footer,
  });

  final IconData icon;
  final String title;
  final String body;
  final bool error;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: error ? colors.errorContainer : colors.surfaceSunken,
          ),
          child: Icon(
            icon,
            size: 26,
            color: error ? colors.onErrorContainer : colors.onSurfaceMuted,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          title,
          style: TextStyle(
            fontFamily: 'Fraunces',
            fontSize: 29,
            fontWeight: FontWeight.w600,
            height: 1.15,
            letterSpacing: 29 * -0.012,
            color: colors.onSurface,
          ),
        ),
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: Text(
            body,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 15,
              height: 1.5,
              color: colors.onSurfaceMuted,
            ),
          ),
        ),
        if (footer != null) footer!,
      ],
    );
  }
}

/// Riepilogo della frase nelle schermate dopo la home.
class SummaryRow extends StatelessWidget {
  const SummaryRow({
    super.key,
    required this.title,
    required this.sub,
    this.onChange,
  });

  final String title;
  final String sub;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.07,
                    color: colors.onSurface,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  sub,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12.5,
                    color: colors.onSurfaceMuted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          if (onChange != null) ...[
            const SizedBox(width: s12),
            Semantics(
              button: true,
              label: tr('change'),
              child: InkWell(
                onTap: onChange,
                borderRadius: BorderRadius.circular(rS),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 48,
                    minWidth: 48,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 12,
                    ),
                    child: Center(
                      child: Text(
                        tr('change'),
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: colors.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Etichetta di campo sopra un input (Impostazioni e ricerca).
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: colors.onSurfaceMuted,
        ),
      ),
    );
  }
}

/// Chip selezionabile: scelta singola (Dove) o multipla (Dove dormire).
class BoardChip extends StatelessWidget {
  const BoardChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.showCheck = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool showCheck;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? colors.primaryContainer : colors.surfaceRaised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rL),
          side: BorderSide(
            color: selected ? colors.primary : colors.outline,
            width: selected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showCheck && selected) ...[
                    Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: colors.onPrimaryContainer,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected
                          ? colors.onPrimaryContainer
                          : colors.onSurface,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pulsante-data: etichetta breve in alto e giorno in basso.
class BoardDateButton extends StatelessWidget {
  const BoardDateButton({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.icon = Icons.calendar_today_rounded,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      button: true,
      label: '$label: $value',
      child: Material(
        color: colors.surfaceRaised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rM),
          side: BorderSide(color: colors.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: colors.onSurfaceMuted,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          value,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface,
                            fontFeatures: tabular,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(icon, size: 18, color: colors.onSurfaceMuted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Selettore numerico con meno / più (Notti, Persone).
class BoardStepper extends StatelessWidget {
  const BoardStepper({
    super.key,
    required this.valueLabel,
    required this.semanticsLabel,
    this.minusKey,
    this.plusKey,
    this.valueKey,
    this.onMinus,
    this.onPlus,
    this.valueWidth = 88,
  });

  final String valueLabel;
  final String semanticsLabel;
  final Key? minusKey;
  final Key? plusKey;
  final Key? valueKey;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;
  final double valueWidth;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepperButton(
          key: minusKey,
          icon: Icons.remove_rounded,
          label: tr('less'),
          onTap: onMinus,
        ),
        SizedBox(
          width: valueWidth,
          child: Semantics(
            label: semanticsLabel,
            child: Text(
              valueLabel,
              key: valueKey,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
                fontFeatures: tabular,
                height: 1.2,
              ),
            ),
          ),
        ),
        _StepperButton(
          key: plusKey,
          icon: Icons.add_rounded,
          label: tr('more'),
          onTap: onPlus,
        ),
      ],
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Material(
        color: colors.surfaceRaised,
        shape: CircleBorder(
          side: BorderSide(
            color: enabled ? colors.outline : colors.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(
              icon,
              size: 20,
              color: enabled ? colors.onSurface : colors.onSurfaceFaint,
            ),
          ),
        ),
      ),
    );
  }
}
