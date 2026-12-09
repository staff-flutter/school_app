// Live map page. Two ways to open it:
//  1. From a trip-log row ("Track live"): LiveTripMapPage(tripLog: row)
//  2. From the sidebar / route with no trip: LiveTripMapPage() — the page then
//     lets the user pick a bus and finds that bus's ongoing trip itself.
//
// UI restyled to match the Driver Trip Tracker / Trip Route screens
// (blue palette like the Live Trip page: blue header, rounded white cards,
// grey stat tiles, amber nudge banner, pulsing live dot).
// Logic (bus picker, findOngoingTrip, LiveTripMap) is unchanged.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:latlong2/latlong.dart';

import 'package:school_app/controllers/auth_controller.dart';
import 'package:school_app/controllers/school_controller.dart';
import 'package:school_app/controllers/transport_controller.dart';
import 'package:school_app/controllers/trip_tracking_controller.dart';
import 'package:school_app/screens/live_trip_map.dart';

/// Design tokens copied from the HTML prototype's :root variables.
class _DG {
  static const bg = Color(0xFFF8FAFC);
  static const ink = Color(0xFF0F172A);
  static const ink2 = Color(0xFF334155);
  static const mute = Color(0xFF64748B);
  static const line = Color(0xFFE2E8F0);
  static const head = Color(0xFFF1F5F9);
  static const pri = Color(0xFF2563EB);
  static const pri2 = Color(0xFF1E40AF);
  static const em = Color(0xFF059669);
  static const emSoft = Color(0xFFD1FAE5);
  static const amSoft = Color(0xFFFEF3C7);
  static const amBorder = Color(0xFFFCD34D);
  static const ro = Color(0xFFE11D48);

  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [pri, pri2],
  );

  static const radius = 16.0;

  static List<BoxShadow> get shadow => [
    BoxShadow(
        color: const Color(0xFF0F172A).withOpacity(.06),
        blurRadius: 2,
        offset: const Offset(0, 1)),
    BoxShadow(
        color: const Color(0xFF0F172A).withOpacity(.10),
        blurRadius: 24,
        spreadRadius: -12,
        offset: const Offset(0, 8)),
  ];

  static BoxDecoration card() => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: line),
    boxShadow: shadow,
  );
}

class LiveTripMapPage extends StatefulWidget {
  /// A Daily Trip Log row. Null or empty = pick a bus on this page.
  final Map<String, dynamic>? tripLog;

  const LiveTripMapPage({super.key, this.tripLog});

  @override
  State<LiveTripMapPage> createState() => _LiveTripMapPageState();
}

class _LiveTripMapPageState extends State<LiveTripMapPage> {
  final AuthController _auth = Get.find<AuthController>();
  final TripTrackingController _tracker = TripTrackingController.to;

  // This route may not have TransportBinding, so create the controller if needed.
  late final TransportController _transport =
  Get.isRegistered<TransportController>()
      ? Get.find<TransportController>()
      : Get.put(TransportController());

  SchoolController? get _school =>
      Get.isRegistered<SchoolController>() ? Get.find<SchoolController>() : null;

  Map<String, dynamic>? _trip; // the trip being shown
  String? _busId;
  bool _loading = false;
  bool _searched = false;

  bool get _pickerMode => widget.tripLog == null || widget.tripLog!['_id'] == null;

  String? get _schoolId {
    final role = _auth.user.value?.role.toLowerCase() ?? '';
    if (role == 'correspondent') return _school?.selectedSchool.value?.id;
    return _auth.user.value?.schoolId;
  }

  String? get _academicYear {
    final role = _auth.user.value?.role.toLowerCase() ?? '';
    String? y = _school?.selectedSchool.value?.currentAcademicYear;
    if ((y == null || y.isEmpty) && role != 'correspondent') {
      y = _auth.userSchool.value?['currentAcademicYear']?.toString();
    }
    return (y == null || y.trim().isEmpty) ? null : y.trim();
  }

  @override
  void initState() {
    super.initState();
    if (_pickerMode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final s = _schoolId;
        if (s != null && s.isNotEmpty) _transport.getBusDropdown(s);
      });
    } else {
      _trip = widget.tripLog;
    }
  }

  String _labelOf(Map b) {
    final number = b['busNumber']?.toString().trim() ?? '';
    final reg = b['registrationNo']?.toString().trim() ?? '';
    if (number.isNotEmpty && reg.isNotEmpty) return '$number · $reg';
    return number.isNotEmpty ? number : (reg.isNotEmpty ? reg : 'Bus');
  }

  Future<void> _findTrip() async {
    final s = _schoolId, b = _busId, y = _academicYear;
    if (s == null || b == null || y == null) return;
    setState(() {
      _loading = true;
      _trip = null;
    });
    final row = await _tracker.findOngoingTrip(
        schoolId: s, busId: b, academicYear: y);
    if (!mounted) return;
    setState(() {
      _trip = row;
      _loading = false;
      _searched = true;
    });
  }

  LatLng? _initialOf(Map<String, dynamic> trip) {
    final loc = trip['lastLocation'];
    if (loc is! Map) return null;
    final lat = loc['lat'], lng = loc['lng'];
    if (lat is num && lng is num) return LatLng(lat.toDouble(), lng.toDouble());
    return null;
  }

  String _selectedBusLabel() {
    final bus = _trip?['busId'];
    if (bus is Map) return _labelOf(bus);
    if (_busId != null) {
      final match = _transport.busDropdown
          .where((b) => b['_id']?.toString() == _busId)
          .toList();
      if (match.isNotEmpty) return _labelOf(match.first);
    }
    return 'No bus selected';
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    // The header is a normal body widget (not a fixed-height AppBar), so it
    // grows with the text size and can never overflow.
    return Scaffold(
      backgroundColor: _DG.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(),
          Expanded(
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_pickerMode) ...[
                      _picker(),
                      const SizedBox(height: 12),
                    ],
                    Expanded(child: _content()),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Equivalent of the HTML ".app-h" block: gradient, small caption,
  /// bold name, small sub-line.
  Widget _header() {
    return SizedBox(
      width: double.infinity,
      child: Container(
        color: _DG.pri,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 18, 14),
            child: Row(
              children: [
                if (Navigator.of(context).canPop())
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () => Navigator.of(context).maybePop(),
                  )
                else
                  const SizedBox(width: 10),
                Expanded(
                  child: Obx(() {
                    // Obx reads busDropdown so the title updates once buses load.
                    _transport.busDropdown.length;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Daily Grades · Live Trip',
                            style: TextStyle(
                                color: Colors.white.withOpacity(.85),
                                fontSize: 12)),
                        const SizedBox(height: 2),
                        Text(
                          _selectedBusLabel(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w800),
                        ),
                        Text(
                          _pickerMode
                              ? (_busId == null
                              ? 'Select a bus to follow it live'
                              : 'Following this bus live')
                              : 'Following this trip live',
                          style: TextStyle(
                              color: Colors.white.withOpacity(.85),
                              fontSize: 12),
                        ),
                      ],
                    );
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// White rounded card with academic-year row + bus dropdown.
  Widget _picker() {
    return Obx(() {
      final buses = _transport.busDropdown.toList();
      final year = _academicYear;
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: _DG.card(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.calendar_today_outlined,
                    size: 18, color: year == null ? _DG.ro : _DG.pri),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    year == null
                        ? 'The academic year is not set for this school.'
                        : 'Academic year: $year',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: year == null ? _DG.ro : _DG.mute),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: buses.any((b) => b['_id']?.toString() == _busId)
                  ? _busId
                  : null,
              isExpanded: true,
              icon: const Icon(Icons.keyboard_arrow_down, color: _DG.ink2),
              decoration: InputDecoration(
                labelText: 'Bus',
                labelStyle: const TextStyle(
                    color: _DG.ink2, fontWeight: FontWeight.w700),
                prefixIcon:
                const Icon(Icons.directions_bus_filled, color: _DG.pri),
                filled: true,
                fillColor: Colors.white,
                contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _DG.line, width: 1.5),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _DG.pri, width: 1.5),
                ),
              ),
              hint: Text(buses.isEmpty ? 'No buses found' : 'Select a bus'),
              style: const TextStyle(
                  color: _DG.ink, fontSize: 15, fontWeight: FontWeight.w700),
              items: buses
                  .map((b) => DropdownMenuItem(
                value: b['_id']?.toString(),
                child:
                Text(_labelOf(b), overflow: TextOverflow.ellipsis),
              ))
                  .toList(),
              onChanged: (v) {
                setState(() => _busId = v);
                _findTrip();
              },
            ),
          ],
        ),
      );
    });
  }

  Widget _content() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _DG.pri));
    }

    final trip = _trip;
    if (trip == null) return _emptyState();

    final status = trip['tripStatus']?.toString();
    final ended = status != null && status != 'ongoing';
    final id = trip['_id'].toString();
    final shortId = id.length > 8 ? id.substring(id.length - 8) : id;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Status line (like "Trip running · GPS on" in the prototype)
        Row(
          children: [
            if (ended)
              const Icon(Icons.stop_circle_outlined,
                  size: 18, color: _DG.mute)
            else
              const _PulseDot(),
            const SizedBox(width: 8),
            Text(
              ended ? 'Trip ended' : 'Trip running · GPS on',
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: ended ? _DG.mute : _DG.em),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Grey stat tiles (".mini")
        Row(
          children: [
            Expanded(child: _tile('TRIP ID', shortId.toUpperCase(), mono: true)),
            const SizedBox(width: 8),
            Expanded(
                child: _tile('STATUS', _capitalize(status ?? 'ongoing'))),
          ],
        ),
        if (ended) ...[
          const SizedBox(height: 10),
          _nudge('This trip has ended. Showing the last known position.'),
        ],
        const SizedBox(height: 12),
        // Map inside a rounded card
        Expanded(
          child: Container(
            decoration: _DG.card(),
            clipBehavior: Clip.antiAlias,
            child: LiveTripMap(
              key: ValueKey(trip['_id']),
              tripId: id,
              initialPosition: _initialOf(trip),
            ),
          ),
        ),
      ],
    );
  }

  Widget _emptyState() {
    final waiting = _busId != null && !_searched;
    final text = _busId == null
        ? 'Select a bus to see its live location.'
        : (_searched
        ? 'No trip is in progress for this bus.'
        : 'Looking for the trip…');
    return Center(
      child: SingleChildScrollView(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: _DG.card(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  gradient: _DG.gradient,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.sensors, color: Colors.white),
              ),
              const SizedBox(height: 14),
              Text(text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: _DG.ink2,
                      fontSize: 14,
                      fontWeight: FontWeight.w600)),
              if (_busId != null && _searched && !waiting) ...[
                const SizedBox(height: 14),
                _gradientButton('Check again', _findTrip),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------------------- pieces

  Widget _tile(String label, String value, {bool mono = false}) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _DG.head,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(
                  color: _DG.mute, fontSize: 11, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: _DG.ink,
                  fontSize: mono ? 13 : 16,
                  fontWeight: FontWeight.w800,
                  fontFamily: mono ? 'monospace' : null)),
        ],
      ),
    );
  }

  /// Amber notice (".nudge").
  Widget _nudge(String text) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _DG.amSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _DG.amBorder, width: 1.5),
      ),
      child: Text(text,
          style: const TextStyle(color: _DG.ink, fontSize: 13)),
    );
  }

  Widget _gradientButton(String label, VoidCallback onTap) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: _DG.gradient,
          borderRadius: BorderRadius.circular(11),
          boxShadow: [
            BoxShadow(
                color: _DG.pri.withOpacity(.35),
                blurRadius: 16,
                spreadRadius: -8,
                offset: const Offset(0, 6)),
          ],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Text(label,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }

  String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// Green pulsing dot (".dot-live" in the prototype).
class _PulseDot extends StatefulWidget {
  const _PulseDot();

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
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
      width: 22,
      height: 22,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(painter: _PulsePainter(_c.value)),
      ),
    );
  }
}

class _PulsePainter extends CustomPainter {
  final double t;
  _PulsePainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final ring = Paint()
      ..color = _DG.em.withOpacity((1 - t) * .5)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, 4.5 + 6.5 * t, ring);
    canvas.drawCircle(center, 4.5, Paint()..color = _DG.em);
  }

  @override
  bool shouldRepaint(_PulsePainter old) => old.t != t;
}