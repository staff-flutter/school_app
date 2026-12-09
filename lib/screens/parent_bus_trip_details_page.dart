// Parent side: live location of the bus assigned to the child.
//
// Everything is resolved dynamically, like MarksList:
//   child   : MyChildrenController.selectedChild (first child if none selected;
//             a dropdown appears when the parent has more than one child)
//   busId   : the student's `busId` field (student model), already loaded in
//             child['studentDetails']; fetched from /api/student/get/:id only
//             when that is missing
//   trip    : GET /api/transport/location-log/trips/live/:busId  (224D, once)
//   updates : emit('join', 'bus:<busId>') + `location:update`
//
// Open it exactly like the marks page:
//   Get.find<MyChildrenController>().selectChild(child);
//   Get.to(() => const ParentBusTrackingPage());
//
// UI REDESIGN ONLY (premium look): rounded blue header with the student picker
// inside it, a live-status card with a pulsing dot, and the map in a rounded
// card. Data loading, socket joins and navigation are unchanged.

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import 'package:school_app/constants/live_tracking_constants.dart';
import 'package:school_app/controllers/my_children_controller.dart';
import 'package:school_app/core/utils/error_handler.dart';
import 'package:school_app/screens/live_trip_map.dart';
import 'package:school_app/services/api_service.dart';
import 'package:school_app/services/tracking_socket_service.dart';

enum _Stage { loading, noChild, noBus, notOngoing, live, error }

/// Design tokens (blue palette shared with the other transport screens).
class _PC {
  static const bg = Color(0xFFF8FAFC);
  static const ink = Color(0xFF0F172A);
  static const ink2 = Color(0xFF334155);
  static const mute = Color(0xFF64748B);
  static const line = Color(0xFFE2E8F0);
  static const head = Color(0xFFF1F5F9);
  static const pri = Color(0xFF2563EB);
  static const pri2 = Color(0xFF1E40AF);
  static const priSoft = Color(0xFFDBEAFE);
  static const em = Color(0xFF059669);
  static const emSoft = Color(0xFFD1FAE5);

  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3B82F6), pri, Color(0xFF1D4ED8)],
  );

  static List<BoxShadow> get shadow => [
    BoxShadow(
        color: const Color(0xFF0F172A).withOpacity(.06),
        blurRadius: 2,
        offset: const Offset(0, 1)),
    BoxShadow(
        color: const Color(0xFF0F172A).withOpacity(.12),
        blurRadius: 28,
        spreadRadius: -12,
        offset: const Offset(0, 10)),
  ];

  static BoxDecoration card() => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    border: Border.all(color: line),
    boxShadow: shadow,
  );
}

class ParentBusTrackingPage extends StatefulWidget {
  const ParentBusTrackingPage({super.key});

  @override
  State<ParentBusTrackingPage> createState() => _ParentBusTrackingPageState();
}

class _ParentBusTrackingPageState extends State<ParentBusTrackingPage> {
  final ApiService _api = Get.find<ApiService>();
  final TrackingSocketService _socket = TrackingSocketService.to;

  List<Map<String, dynamic>> _children = [];
  Map<String, dynamic>? _child;

  _Stage _stage = _Stage.loading;
  String? _busId;
  String? _busLabel;
  String? _tripId;
  LatLng? _initial;
  DateTime? _startedAt;
  String? _error;

  String get _name =>
      (_child?['studentName'] ?? _child?['name'] ?? 'your child').toString();

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    if (_busId != null) _socket.leaveBusRoom(_busId!);
    super.dispose();
  }

  // busId may be a string id or a populated bus object.
  static String? _idOf(dynamic v) {
    if (v == null) return null;
    final s = (v is Map ? v['_id'] : v)?.toString().trim();
    return (s == null || s.isEmpty || s == 'null') ? null : s;
  }

  /// Gets the children from MyChildrenController (waits while it is loading).
  Future<void> _init() async {
    if (!Get.isRegistered<MyChildrenController>()) {
      setState(() => _stage = _Stage.noChild);
      return;
    }
    final c = Get.find<MyChildrenController>();
    for (var i = 0; i < 100 && c.children.isEmpty && c.isLoading.value; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    if (!mounted) return;

    _children = c.children.map((e) => Map<String, dynamic>.from(e)).toList();
    if (_children.isEmpty) {
      setState(() => _stage = _Stage.noChild);
      return;
    }
    final selectedId = c.selectedChild['_id']?.toString();
    _child = _children.firstWhereOrNull((e) => e['_id']?.toString() == selectedId) ??
        _children.first;
    await _loadChild();
  }

  Future<void> _loadChild() async {
    final child = _child;
    if (child == null) return;

    // Leave the previous child's bus room first.
    if (_busId != null) _socket.leaveBusRoom(_busId!);
    _busId = null;
    _tripId = null;
    setState(() {
      _stage = _Stage.loading;
      _error = null;
    });

    try {
      final studentId = child['_id']?.toString() ?? '';
      if (studentId.isEmpty) {
        setState(() => _stage = _Stage.noChild);
        return;
      }

      // The student document is already inside the child (studentDetails).
      Map<String, dynamic> student = {};
      final details = child['studentDetails'];
      if (details is Map && details.isNotEmpty) {
        student = Map<String, dynamic>.from(details);
      } else {
        // Same API MyChildrenController uses (works for the parent role).
        final res = await _api.get('/api/student/get/$studentId');
        if (res.data is! Map || res.data['ok'] != true) {
          throw Exception('Could not load student details');
        }
        student = Map<String, dynamic>.from(res.data['data'] ?? {});
      }

      final raw = student['busId'];
      final busId = _idOf(raw);
      if (busId == null) {
        setState(() => _stage = _Stage.noBus);
        return;
      }
      _busId = busId;
      _busLabel = raw is Map
          ? (raw['busNumber'] ?? raw['registrationNo'])?.toString()
          : null;
      await _checkLive();
    } catch (e) {
      _fail(e);
    }
  }

  /// Calls 224D once per open / per Refresh tap.
  Future<void> _checkLive() async {
    final busId = _busId;
    if (busId == null) return;
    setState(() => _stage = _Stage.loading);
    try {
      final res = await _api.get(LiveTrackingConstants.liveByBus(busId));
      final d = res.data;
      if (d is! Map || d['ok'] != true) {
        throw Exception(d is Map ? (d['message'] ?? 'Could not check the bus') : 'Could not check the bus');
      }

      final tripId = _idOf(d['tripId']);
      if (d['ongoing'] == true && tripId != null) {
        final loc = d['location'];
        LatLng? initial;
        if (loc is Map && loc['lat'] is num && loc['lng'] is num) {
          initial = LatLng((loc['lat'] as num).toDouble(), (loc['lng'] as num).toDouble());
        }
        _socket.joinBusRoom(busId); // only after the live API says "ongoing"
        setState(() {
          _tripId = tripId;
          _initial = initial;
          _startedAt = DateTime.tryParse('${d['tripStartedAt'] ?? ''}')?.toLocal();
          _stage = _Stage.live;
        });
      } else {
        _socket.leaveBusRoom(busId);
        setState(() {
          _tripId = null;
          _stage = _Stage.notOngoing;
        });
      }
    } catch (e) {
      _fail(e);
    }
  }

  void _fail(Object e) {
    if (!mounted) return;
    ErrorHandler.showError(e, 'Could not load the bus location');
    setState(() {
      _error = 'Could not load the bus location. Please try again.';
      _stage = _Stage.error;
    });
  }

  // ───────────────────────────────────────────────────────────────── UI

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goHome();
      },
      child: Scaffold(
        backgroundColor: _PC.bg,
        // Header is a normal body widget, so it grows with the text size
        // and can never overflow.
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(),
            Expanded(child: _content()),
          ],
        ),
      ),
    );
  }

  void _goHome() {
    var found = false;
    Get.until((route) {
      if (route.settings.name == '/homepage') found = true;
      return found || route.isFirst;
    });
    if (!found) Get.offAllNamed('/homepage');
  }

  /// Rounded blue header: caption, title, sub-line and (if the parent has
  /// several children) the student picker card.
  Widget _header() {
    final sub = _child == null
        ? null
        : (_busLabel == null ? _name : '$_name · $_busLabel');
    return Container(
      decoration: const BoxDecoration(
        gradient: _PC.gradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_rounded,
                        color: Colors.white),
                    onPressed: _goHome,
                  ),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Daily Grades · Bus tracking',
                            style: TextStyle(
                                color: Colors.white.withOpacity(.85),
                                fontSize: 12)),
                        const SizedBox(height: 2),
                        const Text('Bus location',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w800)),
                        if (sub != null)
                          Text(sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: Colors.white.withOpacity(.85),
                                  fontSize: 12.5)),
                      ],
                    ),
                  ),
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(.18),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.directions_bus_rounded,
                        color: Colors.white),
                  ),
                ],
              ),
              if (_children.length > 1) ...[
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: _childPicker(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Student dropdown styled as a premium white card.
  Widget _childPicker() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(.15),
              blurRadius: 18,
              spreadRadius: -6,
              offset: const Offset(0, 8)),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              gradient: _PC.gradient,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Text(
              _name.isEmpty ? '?' : _name.trim()[0].toUpperCase(),
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 17),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('STUDENT',
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: .4,
                        color: _PC.mute)),
                DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _child?['_id']?.toString(),
                    isExpanded: true,
                    isDense: true,
                    borderRadius: BorderRadius.circular(14),
                    dropdownColor: Colors.white,
                    icon: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(
                          color: _PC.priSoft, shape: BoxShape.circle),
                      child: const Icon(Icons.keyboard_arrow_down_rounded,
                          color: _PC.pri, size: 22),
                    ),
                    style: const TextStyle(
                        color: _PC.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w800),
                    items: _children
                        .map((c) => DropdownMenuItem(
                      value: c['_id']?.toString(),
                      child: Text(
                          (c['studentName'] ?? c['name'] ?? 'Student')
                              .toString(),
                          overflow: TextOverflow.ellipsis),
                    ))
                        .toList(),
                    onChanged: (v) {
                      final next = _children
                          .firstWhereOrNull((c) => c['_id']?.toString() == v);
                      if (next == null) return;
                      setState(() => _child = next);
                      _loadChild();
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _content() {
    switch (_stage) {
      case _Stage.loading:
        return const Center(child: CircularProgressIndicator(color: _PC.pri));
      case _Stage.noChild:
        return _message(Icons.child_care,
            'No student is linked to this account. Please contact the school.');
      case _Stage.noBus:
        return _message(Icons.directions_bus_outlined,
            'No school bus is assigned to $_name yet. Please contact the school.');
      case _Stage.notOngoing:
        return _message(
          Icons.directions_bus_outlined,
          '${_busLabel ?? 'The bus'} is not on a trip right now. '
              'Live location is shown only while a trip is in progress.',
          action: _gradientButton('Refresh', Icons.refresh_rounded, _checkLive),
        );
      case _Stage.error:
        return _message(
          Icons.error_outline,
          _error ?? 'Something went wrong.',
          action: _gradientButton(
              'Retry', Icons.refresh_rounded, _child == null ? _init : _loadChild),
        );
      case _Stage.live:
        return _live();
    }
  }

  Widget _live() {
    final started = _startedAt == null
        ? 'Trip in progress'
        : 'Started at ${DateFormat('hh:mm a').format(_startedAt!)}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Live status card
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            decoration: _PC.card(),
            child: Row(
              children: [
                const _PulseDot(),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${_busLabel ?? 'Bus'} is on a trip',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: _PC.ink)),
                      const SizedBox(height: 1),
                      Text(started,
                          style: const TextStyle(
                              fontSize: 12.5, color: _PC.mute)),
                    ],
                  ),
                ),
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: _PC.emSoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text('LIVE',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .5,
                          color: _PC.em)),
                ),
                const SizedBox(width: 6),
                Material(
                  color: _PC.priSoft,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _checkLive,
                    child: const Tooltip(
                      message: 'Check again',
                      child: Padding(
                        padding: EdgeInsets.all(9),
                        child: Icon(Icons.refresh_rounded,
                            size: 20, color: _PC.pri),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Map in a rounded card
          Expanded(
            child: Container(
              decoration: _PC.card(),
              clipBehavior: Clip.antiAlias,
              child: LiveTripMap(
                key: ValueKey(_tripId),
                tripId: _tripId!,
                initialPosition: _initial,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _gradientButton(String label, IconData icon, VoidCallback onTap) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: _PC.gradient,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
                color: _PC.pri.withOpacity(.35),
                blurRadius: 16,
                spreadRadius: -6,
                offset: const Offset(0, 6)),
          ],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: Colors.white, size: 18),
                const SizedBox(width: 6),
                Text(label,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _message(IconData icon, String text, {Widget? action}) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(22, 28, 22, 26),
          decoration: _PC.card(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: _PC.gradient,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                        color: _PC.pri.withOpacity(.35),
                        blurRadius: 18,
                        spreadRadius: -6,
                        offset: const Offset(0, 8)),
                  ],
                ),
                child: Icon(icon, size: 30, color: Colors.white),
              ),
              const SizedBox(height: 16),
              Text(text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: _PC.ink2,
                      fontSize: 14.5,
                      height: 1.4,
                      fontWeight: FontWeight.w600)),
              if (action != null) ...[const SizedBox(height: 16), action],
            ],
          ),
        ),
      ),
    );
  }
}

/// Green pulsing dot for the live status.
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
      width: 24,
      height: 24,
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
    canvas.drawCircle(center, 5 + 7 * t,
        Paint()..color = _PC.em.withOpacity((1 - t) * .5));
    canvas.drawCircle(center, 5, Paint()..color = _PC.em);
  }

  @override
  bool shouldRepaint(_PulsePainter old) => old.t != t;
}