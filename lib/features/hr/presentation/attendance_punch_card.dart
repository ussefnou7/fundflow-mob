import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/format/app_value.dart';
import '../../../core/theme/app_text.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_hero.dart';
import '../../../core/widgets/app_panel.dart';
import '../../../core/widgets/app_table.dart';
import '../application/punch_sensors.dart';
import '../domain/hr_models.dart';
import 'hr_widgets.dart';

/// The nearest allowed place and how far the phone is from it.
class PunchRange {
  /// Pairs a place with the measured distance.
  const PunchRange({required this.place, required this.distanceM});

  final HrPlace place;
  final int distanceM;

  /// Whether the phone stands within the place's allowed radius.
  bool get inside => distanceM <= place.radiusM;
}

/// What the punch card is waiting for, if anything.
enum PunchCardWait { none, locating, sending }

/// The punch card: the server's time over the shift dial, whose centre is the
/// hold-to-punch button, then the place that decides how the punch is taken
/// and the day's times.
class PunchCard extends StatelessWidget {
  /// [onPunch] and [onType] are null while the employee may not punch.
  const PunchCard({
    super.key,
    required this.today,
    required this.now,
    required this.punchType,
    required this.wait,
    required this.fix,
    required this.range,
    required this.onPunch,
    required this.onType,
    required this.onRefreshPlace,
  });

  final HrToday today;

  /// The server's time, null until it answered.
  final DateTime? now;
  final String punchType;
  final PunchCardWait wait;
  final PunchFix? fix;
  final PunchRange? range;
  final VoidCallback? onPunch;
  final ValueChanged<String>? onType;
  final VoidCallback? onRefreshPlace;

  /// Lays the card out in the order the employee needs it; while still in,
  /// the expected check-out stands where the last check-out would.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final elapsed = today.elapsedMinutes;
    final outsidePunchHours = today.outsidePunchHours(now);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: appPanelDecoration(tokens),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: _ShiftLine(today: today),
            ),
            Text(
              hrClock(now),
              textAlign: TextAlign.center,
              style: context.text.display.copyWith(fontSize: 30),
            ),
            if (outsidePunchHours)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'البصمة متاحة من ${hrClock(today.shift!.punchFrom)} إلى ${hrClock(today.shift!.punchTo)}',
                  textAlign: TextAlign.center,
                  style: context.text.label.copyWith(color: AppTokens.warning),
                ),
              ),
            const SizedBox(height: 10),
            Center(
              child: _ShiftDial(
                progress: today.shiftProgress(now),
                child: PunchButton(
                  label: punchType == 'IN' ? 'تسجيل الحضور' : 'تسجيل الانصراف',
                  wait: wait,
                  // Once the day is done, another punch is the exception.
                  quiet: today.dayDone,
                  onPunch: onPunch,
                ),
              ),
            ),
            Center(
              child: TextButton(
                onPressed: onType == null
                    ? null
                    : () => onType!(punchType == 'IN' ? 'OUT' : 'IN'),
                child: Text(
                  punchType == 'IN'
                      ? 'تسجيل انصراف بدلًا من الحضور'
                      : 'تسجيل حضور بدلًا من الانصراف',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            const AppHeroHairline(),
            _PlaceLine(
              today: today,
              fix: fix,
              range: range,
              locating: wait == PunchCardWait.locating,
              onRefresh: onRefreshPlace,
            ),
            const AppHeroHairline(),
            AppMetricsGrid(
              metrics: [
                AppMetric('أول حضور', AppValue.text(hrClock(today.firstIn))),
                // While still in, the day's expected end is more useful than
                // the last check-out.
                if (today.stillIn && today.expectedOut != null)
                  AppMetric(
                    'الانصراف المتوقع',
                    AppValue.text(hrClock(today.expectedOut)),
                  )
                else
                  AppMetric(
                    'آخر انصراف',
                    AppValue.text(hrClock(today.lastOut)),
                  ),
                AppMetric(
                  'مدة التواجد',
                  AppValue.text(elapsed == null ? '—' : hrDuration(elapsed)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The card's loading shape: its panel and dial, so little moves on load.
class PunchCardPlaceholder extends StatelessWidget {
  const PunchCardPlaceholder({super.key});

  /// Draws the empty dial where the button will appear.
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'جارٍ التحميل',
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 90),
      decoration: appPanelDecoration(context.tokens),
      child: Center(
        child: _ShiftDial(
          progress: null,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: context.tokens.wash,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    ),
  );
}

class _ShiftLine extends StatelessWidget {
  const _ShiftLine({required this.today});

  final HrToday today;

  /// Names the shift beside where the employee stands in the day.
  @override
  Widget build(BuildContext context) {
    final shift = today.shift;
    return Row(
      children: [
        Expanded(
          child: Text(
            shift == null
                ? 'لا توجد وردية اليوم'
                : '${shift.name} · ${hrTimeRange(hrTime(shift.startTime), hrTime(shift.endTime))}',
            style: context.text.label,
          ),
        ),
        const SizedBox(width: AppSpace.xs),
        if (today.nextPunch == 'OUT')
          const AppTag('حاضر', tone: AppTone.success)
        else if (today.dayDone)
          const AppTag('تم الانصراف')
        else
          const AppTag('لم يُسجَّل الحضور'),
      ],
    );
  }
}

/// The ring around the button: how much of the shift's time has passed.
class _ShiftDial extends StatelessWidget {
  const _ShiftDial({required this.progress, required this.child});

  /// Between 0 and 1; null (no shift) leaves the ring empty.
  final double? progress;
  final Widget child;

  /// Keeps one size on every phone; the words inside shrink to fit.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return CustomPaint(
      painter: _ArcPainter(
        fraction: progress ?? 0,
        color: tokens.brand,
        track: tokens.washStrong,
        width: 7,
      ),
      child: SizedBox.square(
        dimension: 224,
        child: Padding(padding: const EdgeInsets.all(18), child: child),
      ),
    );
  }
}

/// Hold to punch: the print fills from the bottom while the finger stays on
/// it and punches once full; letting go early drains it. While the punch is
/// on its way the print breathes.
class PunchButton extends StatefulWidget {
  /// A null [onPunch] shows the button as unavailable.
  const PunchButton({
    super.key,
    required this.label,
    required this.wait,
    required this.onPunch,
    this.quiet = false,
  });

  final String label;
  final PunchCardWait wait;
  final VoidCallback? onPunch;

  /// Outlined instead of filled, when punching is not what the day expects.
  final bool quiet;

  /// Keeps how full the print is between frames.
  @override
  State<PunchButton> createState() => _PunchButtonState();
}

class _PunchButtonState extends State<PunchButton>
    with SingleTickerProviderStateMixin {
  static const _hold = Duration(milliseconds: 750);
  late final _fill = AnimationController(vsync: this, duration: _hold)
    ..addStatusListener(_filled);
  bool _holding = false;

  bool get _busy => widget.wait != PunchCardWait.none;
  bool get _enabled => widget.onPunch != null && !_busy;

  /// Breathes from the start when the card opens while already waiting.
  @override
  void initState() {
    super.initState();
    if (_busy) _breathe();
  }

  /// Starts breathing when a wait begins and drains when it ends.
  @override
  void didUpdateWidget(PunchButton old) {
    super.didUpdateWidget(old);
    final wasBusy = old.wait != PunchCardWait.none;
    if (_busy && !wasBusy) _breathe();
    if (!_busy && wasBusy) _drain();
  }

  /// Stops the animation with the button.
  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  /// Rises and falls gently for as long as the wait lasts.
  void _breathe() => _fill.repeat(
    min: .4,
    max: 1,
    reverse: true,
    period: const Duration(milliseconds: 900),
  );

  /// Empties the print back to its resting look.
  void _drain() => _fill.animateBack(
    0,
    duration: const Duration(milliseconds: 450),
    curve: Curves.easeOut,
  );

  /// Punches once the print is full, only if the finger is still down.
  void _filled(AnimationStatus status) {
    if (status != AnimationStatus.completed || !_holding) return;
    _holding = false;
    _fire();
  }

  /// Hands the punch over; also the direct action for screen readers.
  void _fire() {
    HapticFeedback.mediumImpact();
    widget.onPunch?.call();
    // Stays full while the punch is under way; drains if nothing started.
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted && !_busy) _drain();
      })
      ..scheduleFrame();
  }

  /// Starts filling from wherever the print stands.
  void _press() {
    if (!_enabled) return;
    _holding = true;
    HapticFeedback.selectionClick();
    _fill.animateTo(
      1,
      duration: _hold * (1 - _fill.value),
      curve: Curves.linear,
    );
  }

  /// Gives up the punch when the finger leaves early.
  void _release() {
    if (!_holding) return;
    _holding = false;
    if (!_busy) _drain();
  }

  /// Says what the button does now, or what it is waiting for.
  String get _title => switch (widget.wait) {
    PunchCardWait.locating => 'جارٍ تحديد الموقع…',
    PunchCardWait.sending => 'جارٍ التسجيل…',
    PunchCardWait.none => widget.label,
  };

  /// Guides the finger under the title.
  String get _hint {
    if (widget.onPunch == null) return 'غير متاح';
    if (_busy) return 'يُرجى الانتظار';
    return _holding ? 'استمر في الضغط' : 'اضغط مطولًا';
  }

  /// Draws the circle, its print and its words in the state's colours.
  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final available = widget.onPunch != null;
    final (Color ground, Color ink) = !available
        ? (tokens.sunken, tokens.muted)
        : widget.quiet
        ? (Colors.white, tokens.brand)
        : (tokens.brand, Colors.white);
    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.label,
      hint: 'اضغط مطولًا للتسجيل',
      onTap: _enabled ? _fire : null,
      excludeSemantics: true,
      child: GestureDetector(
        onTapDown: (_) => _press(),
        onTapUp: (_) => _release(),
        onTapCancel: _release,
        child: AnimatedBuilder(
          animation: _fill,
          builder: (context, _) => CustomPaint(
            foregroundPainter: _ArcPainter(
              fraction: _fill.value,
              color: ink,
              width: 4,
              inset: 6,
            ),
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(
                color: ground,
                shape: BoxShape.circle,
                border: available && !widget.quiet
                    ? null
                    : Border.all(color: tokens.line, width: 1.5),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Print(fraction: _fill.value, color: ink),
                    const SizedBox(height: 6),
                    Text(
                      _title,
                      style: context.text.section.copyWith(
                        fontSize: 15.5,
                        color: ink,
                      ),
                    ),
                    Text(
                      _hint,
                      style: context.text.caption.copyWith(
                        fontSize: 12,
                        color: available && !widget.quiet
                            ? Colors.white.withValues(alpha: .82)
                            : tokens.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Print extends StatelessWidget {
  const _Print({required this.fraction, required this.color});

  final double fraction;
  final Color color;

  /// Whole at rest; once touched it fades and fills again from the bottom.
  @override
  Widget build(BuildContext context) {
    final faded = 1 - .65 * math.min(1, fraction * 6);
    return SizedBox.square(
      dimension: 62,
      child: Stack(
        children: [
          Icon(
            LucideIcons.fingerprint,
            size: 62,
            color: color.withValues(alpha: faded),
          ),
          ClipRect(
            clipper: _RisingFill(fraction),
            child: Icon(LucideIcons.fingerprint, size: 62, color: color),
          ),
        ],
      ),
    );
  }
}

/// An arc from the top, clockwise, over an optional full track.
class _ArcPainter extends CustomPainter {
  const _ArcPainter({
    required this.fraction,
    required this.color,
    required this.width,
    this.track,
    this.inset = 0,
  });

  final double fraction;
  final Color color;
  final double width;
  final Color? track;

  /// How far the arc sits inside the edge.
  final double inset;

  /// Draws the track first, then the part already passed.
  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(inset + width / 2);
    final brush = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    if (track != null) canvas.drawOval(rect, brush..color = track!);
    if (fraction <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * math.min(1, fraction),
      false,
      brush..color = color,
    );
  }

  /// Repaints as time passes, the print fills or the identity changes.
  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.fraction != fraction || old.color != color || old.track != track;
}

/// The lower [fraction] of the print, the part already "filled".
class _RisingFill extends CustomClipper<Rect> {
  const _RisingFill(this.fraction);

  final double fraction;

  /// Keeps the bottom part of the icon.
  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, size.height * (1 - fraction), size.width, size.height);

  /// Follows the fill frame by frame.
  @override
  bool shouldReclip(_RisingFill old) => old.fraction != fraction;
}

class _PlaceLine extends StatelessWidget {
  const _PlaceLine({
    required this.today,
    required this.fix,
    required this.range,
    required this.locating,
    required this.onRefresh,
  });

  final HrToday today;
  final PunchFix? fix;
  final PunchRange? range;
  final bool locating;
  final VoidCallback? onRefresh;

  static const _noteFollows = 'تُسجَّل البصمة مع ملاحظة للموارد البشرية';

  /// Chooses the icon, tone and words for what is known about the place.
  (IconData, AppTone, String, String) _state() {
    final fix = this.fix;
    final range = this.range;
    if (!today.needsPlace) {
      return (
        LucideIcons.globe,
        AppTone.neutral,
        'الحضور من أي مكان',
        'لا يُشترط موقع محدد لتسجيل البصمة',
      );
    }
    if (locating) {
      return (
        LucideIcons.locateFixed,
        AppTone.neutral,
        'جارٍ تحديد موقعك…',
        'يُرجى التأكد من تشغيل خدمة الموقع',
      );
    }
    if (fix != null && !fix.located) {
      return (
        LucideIcons.mapPinOff,
        AppTone.warning,
        'الموقع غير متاح',
        '${fix.problem ?? 'تعذّر تحديد الموقع'} · $_noteFollows',
      );
    }
    if (fix != null && range != null) {
      final measured = [
        'تبعد ${range.distanceM} م من ${range.place.radiusM} م',
        if (fix.accuracyM != null) 'الدقة ${fix.accuracyM} م',
      ].join(' · ');
      if (fix.mocked) {
        return (
          LucideIcons.mapPinOff,
          AppTone.danger,
          'موقع غير حقيقي: ${range.place.name}',
          '$measured · $_noteFollows',
        );
      }
      return range.inside
          ? (
              LucideIcons.mapPinCheck,
              AppTone.success,
              'داخل نطاق ${range.place.name}',
              measured,
            )
          : (
              LucideIcons.mapPin,
              AppTone.warning,
              'خارج نطاق ${range.place.name}',
              '$measured · $_noteFollows',
            );
    }
    return (
      LucideIcons.mapPin,
      AppTone.neutral,
      today.places.isEmpty ? 'لا توجد مواقع محددة' : 'لم يُحدَّد الموقع بعد',
      'اضغط تحديث لتحديد موقعك',
    );
  }

  /// Tells the employee, before pressing, how the punch will be taken.
  @override
  Widget build(BuildContext context) {
    final (icon, tone, title, detail) = _state();
    final color = tone.foreground(context.tokens);
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        16,
        8,
        today.needsPlace ? 3 : 16,
        8,
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.text.section.copyWith(
                    fontSize: 13.5,
                    color: color,
                  ),
                ),
                Text(
                  detail,
                  style: context.text.caption.copyWith(
                    fontSize: 12,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          if (today.needsPlace)
            IconButton(
              tooltip: 'تحديث الموقع',
              onPressed: onRefresh,
              style: IconButton.styleFrom(
                foregroundColor: context.tokens.muted,
                minimumSize: const Size(44, 44),
              ),
              icon: const Icon(LucideIcons.refreshCw, size: 18),
            ),
        ],
      ),
    );
  }
}
