// Live Bus Location Tracking
//
// One-button trip control: "Start trip" ⇄ "End trip".
// No pop-ups: every state change is animated on the screen itself
// (button colour morph, live card sliding in, counters ticking).
//
// schoolId, busId and academicYear are resolved by LiveTripPage.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import 'package:school_app/controllers/trip_tracking_controller.dart';
import 'package:school_app/services/tracking_socket_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Shared animated building blocks (also used by LiveTripPage)
// ─────────────────────────────────────────────────────────────────────────────

/// Fades + slides its child up when it first appears. [order] staggers
/// several sections so they cascade in.
class Appear extends StatelessWidget {
  final Widget child;
  final int order;
  const Appear({super.key, required this.child, this.order = 0});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + order * 110),
      curve: Curves.easeOutCubic,
      builder: (_, v, c) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, 18 * (1 - v)), child: c),
      ),
      child: child,
    );
  }
}

/// Smoothly swaps between widgets (null = nothing). Give each different child
/// its own Key. Height animates, so the layout never jumps.
class AppearSwap extends StatelessWidget {
  final Widget? child;
  const AppearSwap({super.key, this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 320),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (c, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
            position: Tween<Offset>(
                begin: const Offset(0, -.06), end: Offset.zero)
                .animate(a),
            child: c,
          ),
        ),
        child: child ?? const SizedBox.shrink(key: ValueKey('__empty__')),
      ),
    );
  }
}

/// Pulsing dot (live indicator).
class LivePulseDot extends StatefulWidget {
  final Color color;
  final double size;
  const LivePulseDot(
      {super.key, this.color = const Color(0xFF059669), this.size = 24});

  @override
  State<LivePulseDot> createState() => _LivePulseDotState();
}

class _LivePulseDotState extends State<LivePulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(
            painter: _PulsePainter(_c.value, widget.color, widget.size)),
      ),
    );
  }
}

class _PulsePainter extends CustomPainter {
  final double t;
  final Color color;
  final double size;
  _PulsePainter(this.t, this.color, this.size);

  @override
  void paint(Canvas canvas, Size s) {
    final center = s.center(Offset.zero);
    final core = size * .21;
    canvas.drawCircle(center, core + size * .29 * t,
        Paint()..color = color.withOpacity((1 - t) * .5));
    canvas.drawCircle(center, core, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PulsePainter old) => old.t != t || old.color != color;
}

// ─────────────────────────────────────────────────────────────────────────────

class LiveTripControlScreen extends StatelessWidget {
  final String schoolId;
  final String busId;
  final String academicYear;

  /// Optional display name, e.g. "Bus-001 · TN-BQ-2025".
  final String? busLabel;

  const LiveTripControlScreen({
    super.key,
    required this.schoolId,
    required this.busId,
    required this.academicYear,
    this.busLabel,
  });

  static const Color _borderColor = Color(0xFFE2E8F0);
  static const Color _tileBg = Color(0xFFEEF3FA);
  static const Color _ink = Color(0xFF0F172A);
  static const Color _mute = Color(0xFF64748B);

  @override
  Widget build(BuildContext context) {
    final c = TripTrackingController.to;
    final socket = TrackingSocketService.to;
    final time = DateFormat('hh:mm:ss a');

    return Obx(() {
      final active = c.isTripActive;
      final busy = c.isBusy.value;

      // Another bus's trip is running on this phone.
      final otherBus = active && c.busId.value != busId;
      final color = active ? Colors.red.shade600 : Colors.green.shade700;
      final disabled = busy || otherBus;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Info tiles ──────────────────────────────────────────────────
          Row(
            children: [
              Expanded(flex: 3, child: _tile("TODAY'S BUS", busLabel ?? 'Bus')),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: _tile('ACADEMIC YEAR', academicYear)),
            ],
          ),
          const SizedBox(height: 14),

          // ── The one button: colour morphs green ⇄ red ───────────────────
          AnimatedContainer(
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic,
            height: 58,
            decoration: BoxDecoration(
              color: disabled ? color.withOpacity(.55) : color,
              borderRadius: BorderRadius.circular(16),
              boxShadow: disabled
                  ? const []
                  : [
                BoxShadow(
                  color: color.withOpacity(.38),
                  blurRadius: 16,
                  spreadRadius: -4,
                  offset: const Offset(0, 7),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: disabled
                    ? null
                    : () {
                  HapticFeedback.mediumImpact();
                  if (active) {
                    c.endTrip();
                  } else {
                    c.startTrip(
                        schoolId: schoolId,
                        busId: busId,
                        academicYear: academicYear);
                  }
                },
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    transitionBuilder: (w, a) => FadeTransition(
                        opacity: a,
                        child: ScaleTransition(scale: a, child: w)),
                    child: busy
                        ? const SizedBox(
                        key: ValueKey('busy'),
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 3))
                        : Row(
                      key: ValueKey(active),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                            active
                                ? Icons.stop_rounded
                                : Icons.play_arrow_rounded,
                            size: 28,
                            color: Colors.white),
                        const SizedBox(width: 6),
                        Text(active ? 'End trip' : 'Start trip',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          AppearSwap(
            child: otherBus
                ? const Padding(
              key: ValueKey('other-bus'),
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'A trip for another bus is running on this phone. End it first.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.red, fontSize: 12.5),
              ),
            )
                : null,
          ),

          const SizedBox(height: 14),

          // ── Live card ⇄ idle hint (animated swap) ───────────────────────
          AppearSwap(
            child: active
                ? _liveCard(c, socket, time)
                : const Padding(
              key: ValueKey('idle'),
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                'Tap Start trip when the bus leaves. Location is shared until '
                    'you tap End trip, even if you switch apps or lock the phone.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: Colors.black54, fontSize: 12.5, height: 1.4),
              ),
            ),
          ),
        ],
      );
    });
  }

  Widget _liveCard(
      TripTrackingController c, TrackingSocketService socket, DateFormat time) {
    final online = socket.isConnected.value;
    final sent = c.pingsSent.value;
    final idle = c.isIdleMode.value;

    return Container(
      key: const ValueKey('live'),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _borderColor),
        boxShadow: const [
          BoxShadow(
              color: Color(0x120F172A), blurRadius: 16, offset: Offset(0, 6)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const LivePulseDot(),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Sharing live location',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: _ink)),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: online
                      ? const Color(0xFFD1FAE5)
                      : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(online ? 'Online' : 'Reconnecting…',
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: online
                            ? const Color(0xFF059669)
                            : const Color(0xFFB45309))),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _stat(
                    'STARTED',
                    Text(
                        c.tripStartedAt.value == null
                            ? '-'
                            : time.format(c.tripStartedAt.value!),
                        style: _statStyle)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _stat(
                  'LOCATIONS SENT',
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 280),
                    transitionBuilder: (w, a) => FadeTransition(
                        opacity: a,
                        child: ScaleTransition(scale: a, child: w)),
                    child: Text('$sent',
                        key: ValueKey(sent), style: _statStyle),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _stat(
                    'LAST SENT',
                    Text(
                        c.lastPingAt.value == null
                            ? 'Waiting for GPS…'
                            : time.format(c.lastPingAt.value!),
                        style: _statStyle)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _stat(
                    'MODE',
                    Text(idle ? 'Stopped · 60 s' : 'Moving · 15 s',
                        style: _statStyle)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static const TextStyle _statStyle = TextStyle(
      fontSize: 13.5, fontWeight: FontWeight.w800, color: _ink);

  Widget _stat(String label, Widget value) => Container(
    padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
    decoration: BoxDecoration(
      color: _tileBg,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: .3,
                color: _mute)),
        const SizedBox(height: 3),
        value,
      ],
    ),
  );

  Widget _tile(String label, String value) => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
    decoration: BoxDecoration(
      color: _tileBg,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 11, fontWeight: FontWeight.w700, color: _mute)),
        const SizedBox(height: 3),
        Text(value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 14.5, fontWeight: FontWeight.w800, color: _ink)),
      ],
    ),
  );
}