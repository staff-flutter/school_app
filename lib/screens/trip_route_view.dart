// Route history of ONE trip (admin side), from the stored GPS
// points: GET /api/transport/location-log/trips/location-history/:schoolId/:tripId (224E)
//
//  • TripRouteView : embeddable widget (route on a map + stats + replay).
//      - embedded (mapHeight given)  -> put it under a trip log's details
//      - full screen (no mapHeight)  -> map fills the available space
//  • TripRoutePage : Scaffold around TripRouteView for a Daily Trip Log row.
//
// UI REDESIGN ONLY: styled after the "Trip Replay & Breadcrumb Trail" screen in
// DG-Transport-Live-Tracking.html (rounded cards, indigo palette, gradient play
// button, legend, tile stats). API calls, parsing, controllers and replay logic
// are unchanged.
//
// The 224E response shape is not documented yet, so the parser accepts the
// common shapes (list under data / logs / locations / points / history, with
// lat+lng, latitude+longitude, location{...} or GeoJSON coordinates). If no
// points are found the screen shows the keys it received, to fix the parser.

import 'dart:async';
import 'dart:core';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import 'package:school_app/constants/api_constants.dart';
import 'package:school_app/constants/live_tracking_constants.dart';
import 'package:school_app/controllers/auth_controller.dart';
import 'package:school_app/controllers/school_controller.dart';
import 'package:school_app/controllers/transport_controller.dart';
import 'package:school_app/controllers/trip_tracking_controller.dart';
import 'package:school_app/core/utils/error_handler.dart';
import 'package:school_app/services/api_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Design tokens. Blue palette matches the Live Trip page. Change `pri` / `pri2`
// here to re-colour the whole screen.
// ─────────────────────────────────────────────────────────────────────────────
class _RC {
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
  static const ro = Color(0xFFE11D48);

  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [pri, pri2],
  );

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
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: line),
    boxShadow: shadow,
  );

  static InputDecoration field(String label, IconData icon) => InputDecoration(
    labelText: label,
    labelStyle: const TextStyle(color: ink2, fontWeight: FontWeight.w700),
    floatingLabelStyle:
    const TextStyle(color: pri, fontWeight: FontWeight.w700),
    prefixIcon: Icon(icon, color: pri, size: 20),
    filled: true,
    fillColor: Colors.white,
    contentPadding:
    const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: line, width: 1.5),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: line, width: 1.5),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: pri, width: 1.5),
    ),
  );

  static const fieldText =
  TextStyle(color: ink, fontSize: 14.5, fontWeight: FontWeight.w700);
}

// ─────────────────────────────────────────────────────────────────────────────
// Full page. Two ways to open it:
//  1. From a trip-log row: TripRoutePage(tripLog: row)
//  2. From the sidebar / route: TripRoutePage() — pick a bus, then a trip.
// ─────────────────────────────────────────────────────────────────────────────
class TripRoutePage extends StatefulWidget {
  final Map<String, dynamic>? tripLog;
  final String? tripId;

  const TripRoutePage({super.key, this.tripLog, this.tripId});

  @override
  State<TripRoutePage> createState() => _TripRoutePageState();
}

class _TripRoutePageState extends State<TripRoutePage> {
  final AuthController _auth = Get.find<AuthController>();
  final ApiService _api = Get.find<ApiService>();

  // This route may not have TransportBinding.
  late final TransportController _transport =
  Get.isRegistered<TransportController>()
      ? Get.find<TransportController>()
      : Get.put(TransportController());

  SchoolController? get _school =>
      Get.isRegistered<SchoolController>() ? Get.find<SchoolController>() : null;

  final List<Worker> _workers = [];

  String? _busId;
  List _trips = [];
  String? _selectedTripId;
  bool _loadingTrips = false;
  bool _searched = false;

  String? get _effectiveTripId {
    if (_selectedTripId != null && _selectedTripId!.isNotEmpty) {
      return _selectedTripId;
    }
    final logId = widget.tripLog?['_id']?.toString();
    if (logId != null && logId.isNotEmpty && logId != 'null') return logId;
    final argId = widget.tripId;
    if (argId != null && argId.isNotEmpty) return argId;
    return null; // no fallback to the active trip
  }

  bool get _pickerMode =>
      widget.tripLog?['_id'] == null &&
          (widget.tripId == null || widget.tripId!.isEmpty);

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
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadBuses());
      if (_school != null) {
        _workers.add(ever(_school!.selectedSchool, (_) {
          if (mounted) _resetAndReload();
        }));
      }
      _workers.add(ever(_auth.user, (_) {
        if (mounted) _resetAndReload();
      }));
    } else {
      _selectedTripId = _effectiveTripId;
    }
  }

  @override
  void dispose() {
    for (final w in _workers) {
      w.dispose();
    }
    super.dispose();
  }

  void _loadBuses() {
    final s = _schoolId;
    if (s != null && s.isNotEmpty) _transport.getBusDropdown(s);
  }

  void _resetAndReload() {
    setState(() {
      _busId = null;
      _trips = [];
      _selectedTripId = null;
      _searched = false;
    });
    _loadBuses();
  }

  String _labelOf(Map b) {
    final number = b['busNumber']?.toString().trim() ?? '';
    final reg = b['registrationNo']?.toString().trim() ?? '';
    if (number.isNotEmpty && reg.isNotEmpty) return '$number · $reg';
    return number.isNotEmpty ? number : (reg.isNotEmpty ? reg : 'Bus');
  }

  String _tripLabel(Map<String, dynamic> t) {
    final d =
    DateTime.tryParse('${t['tripStartedAt'] ?? t['date'] ?? ''}')?.toLocal();
    final when =
    d == null ? 'Trip' : DateFormat('dd MMM yyyy, hh:mm a').format(d);
    final status = t['tripStatus']?.toString();
    return status == null ? when : '$when · $status';
  }

  Future<void> _loadTrips() async {
    final s = _schoolId, b = _busId, y = _academicYear;
    if (s == null || b == null || y == null) return;
    setState(() {
      _loadingTrips = true;
      _trips = [];
      _selectedTripId = null;
    });
    final list = [];
    try {
      final res = await _api.get(
        ApiConstants.getAllDailyTripLogs,
        queryParameters: {
          'schoolId': s,
          'busId': b,
          'academicYear': y,
          'page': 1,
          'limit': 50,
        },
      );
      if (res.data?['ok'] == true) {
        for (final raw in (res.data['data'] as List? ?? [])) {
          if (raw is! Map) continue;
          final bus = raw['busId'];
          final logBusId =
          bus is Map ? bus['_id']?.toString() : bus?.toString();
          if (logBusId == b) list.add(Map<String, dynamic>.from(raw));
        }
      }
    } catch (e) {
      ErrorHandler.showError(e, 'Could not load trips');
    }
    if (!mounted) return;
    setState(() {
      _trips = list;
      _loadingTrips = false;
      _searched = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    String title = 'Trip Route';
    String? subtitle;
    final log = widget.tripLog;
    if (log != null) {
      final bus = log['busId'];
      final busLabel = bus is Map
          ? (bus['busNumber'] ?? bus['registrationNo'] ?? 'Bus').toString()
          : 'Bus';
      final date = DateTime.tryParse('${log['date'] ?? ''}');
      title = 'Route · $busLabel';
      subtitle =
      date == null ? null : DateFormat('dd MMM yyyy').format(date.toLocal());
    }

    return Scaffold(
      backgroundColor: _RC.bg,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(72),
        child: Container(
          color: _RC.pri,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 18, 12),
              child: Row(
                children: [
                  if (Navigator.of(context).canPop())
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: () => Navigator.of(context).maybePop(),
                    )
                  else
                    const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Daily Grades · Trip Replay',
                            style: TextStyle(
                                color: Colors.white.withOpacity(.85),
                                fontSize: 12)),
                        const SizedBox(height: 2),
                        Text(
                          subtitle == null ? title : '$title · $subtitle',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          if (_pickerMode) _picker(),
          Expanded(child: _content()),
        ],
      ),
    );
  }

  Widget _picker() {
    return Obx(() {
      final buses = _transport.busDropdown.toList();
      final year = _academicYear;
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: _RC.card(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (year == null)
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text(
                    'The academic year is not set for this school.',
                    style: TextStyle(
                        color: _RC.ro,
                        fontWeight: FontWeight.w700,
                        fontSize: 13),
                  ),
                ),
              DropdownButtonFormField<String>(
                value: buses.any((b) => b['_id']?.toString() == _busId)
                    ? _busId
                    : null,
                isExpanded: true,
                icon: const Icon(Icons.keyboard_arrow_down, color: _RC.ink2),
                style: _RC.fieldText,
                decoration: _RC.field('Bus', Icons.directions_bus_filled),
                hint: Text(buses.isEmpty ? 'No buses found' : 'Select a bus'),
                items: buses
                    .map(
                      (b) => DropdownMenuItem(
                    value: b['_id']?.toString(),
                    child:
                    Text(_labelOf(b), overflow: TextOverflow.ellipsis),
                  ),
                )
                    .toList(),
                onChanged: (v) {
                  setState(() => _busId = v);
                  _loadTrips();
                },
              ),
              if (_trips.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _trips
                      .any((t) => t['_id']?.toString() == _selectedTripId)
                      ? _selectedTripId
                      : null,
                  isExpanded: true,
                  icon: const Icon(Icons.keyboard_arrow_down, color: _RC.ink2),
                  style: _RC.fieldText,
                  decoration: _RC.field('Trip', Icons.route_rounded),
                  hint: const Text('Select a trip'),
                  items: _trips
                      .map(
                        (t) => DropdownMenuItem(
                      value: t['_id']?.toString(),
                      child: Text(
                        _tripLabel(t),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                      .toList(),
                  onChanged: (v) => setState(() => _selectedTripId = v),
                ),
              ],
            ],
          ),
        ),
      );
    });
  }

  Widget _content() {
    if (_loadingTrips) {
      return const Center(child: CircularProgressIndicator(color: _RC.pri));
    }

    final tripId = _effectiveTripId;
    if (tripId == null || tripId.isEmpty) {
      final text = _busId == null
          ? 'Select a bus to see its trip routes.'
          : (_searched
          ? (_trips.isEmpty
          ? 'No trips found for this bus.'
          : 'Select a trip to see its route.')
          : 'Looking for trips…');
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: _StateCard(icon: Icons.route_rounded, text: text),
        ),
      );
    }

    // schoolId is resolved inside TripRouteView; the key reloads it per trip.
    return TripRouteView(key: ValueKey(tripId), tripId: tripId);
  }
}

/// Rounded white card with a gradient icon + message (empty / error states).
class _StateCard extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;
  const _StateCard({required this.icon, required this.text, this.action});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: _RC.card(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              gradient: _RC.gradient,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: Colors.white),
          ),
          const SizedBox(height: 14),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: _RC.ink2, fontSize: 14, fontWeight: FontWeight.w600),
          ),
          if (action != null) ...[const SizedBox(height: 10), action!],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Embeddable widget
// ─────────────────────────────────────────────────────────────────────────────
class _Pt {
  final LatLng pos;
  final DateTime? time;
  final double? speedMps;
  final double? accuracy;
  const _Pt(this.pos, this.time, this.speedMps, this.accuracy);
}

class TripRouteView extends StatefulWidget {
  final String? schoolId;
  final String? tripId;

  /// Null = fill the space (use inside Expanded / a page body).
  /// A value = fixed-height map, for embedding inside a scroll view.
  final double? mapHeight;

  const TripRouteView({
    super.key,
    this.schoolId,
    this.tripId,
    this.mapHeight,
  });

  @override
  State<TripRouteView> createState() => _TripRouteViewState();
}

class _TripRouteViewState extends State<TripRouteView> {
  static const _speeds = [1, 2, 4, 8];
  static const _maxGoodAccuracy = 50.0; // metres

  // OpenStreetMap tiles (no API key needed). CARTO tiles now require a key.
  static const _tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  final ApiService _api = Get.find<ApiService>();

  bool _loading = true;
  String? _error;
  String? _unexpected; // keys of an unrecognised response (developer aid)
  List<_Pt> _all = [];
  Map<String, dynamic>? _trip; // optional trip summary inside the response

  bool _hideLowAccuracy = true;
  int _idx = 0;
  bool _playing = false;
  int _speedIdx = 0;
  Timer? _timer;

  String? get _schoolId {
    if (widget.schoolId != null && widget.schoolId!.isNotEmpty) {
      return widget.schoolId;
    }
    final auth = Get.find<AuthController>();
    final role = auth.user.value?.role.toLowerCase() ?? '';
    if (role == 'correspondent') {
      final school = Get.isRegistered<SchoolController>()
          ? Get.find<SchoolController>()
          : null;
      return school?.selectedSchool.value?.id;
    }
    return auth.user.value?.schoolId;
  }

  String? get _tripId {
    if (widget.tripId != null && widget.tripId!.isNotEmpty) {
      return widget.tripId;
    }
    if (Get.isRegistered<TripTrackingController>()) {
      return TripTrackingController.to.tripId.value;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // ── data ──────────────────────────────────────────────────────────────────
  Future<void> _load() async {
    _timer?.cancel();
    setState(() {
      _loading = true;
      _error = null;
      _unexpected = null;
      _playing = false;
      _idx = 0;
    });

    try {
      final schoolId = _schoolId;
      final tripId = _tripId;
      if (schoolId == null || schoolId.isEmpty) {
        throw Exception('School not available');
      }
      if (tripId == null || tripId.isEmpty) {
        throw Exception('Trip not available');
      }

      final res = await _api.get(
        LiveTrackingConstants.locationHistory(schoolId, tripId),
      );
      final body = res.data;
      debugPrint('[ROUTE] raw body: $body');
      if (body is Map && body['ok'] == false) {
        throw Exception(body['message'] ?? 'Could not load the route');
      }

      final list = _findList(body);
      final pts = <_Pt>[];
      for (final raw in list) {
        final p = _parsePoint(raw);
        if (p != null) pts.add(p);
      }
      pts.sort((a, b) {
        if (a.time == null || b.time == null) return 0;
        return a.time!.compareTo(b.time!);
      });

      Map<String, dynamic>? trip;
      if (body is Map) {
        if (body['trip'] is Map) {
          trip = Map<String, dynamic>.from(body['trip']);
        } else if (body['data'] is Map) {
          trip = Map<String, dynamic>.from(body['data']);
        }
      }
      if (pts.isEmpty && body is Map && list.isEmpty) {
        _unexpected = body.keys.join(', ');
        debugPrint('[ROUTE] no points found; response keys: $_unexpected');
      }

      if (!mounted) return;
      setState(() {
        _all = pts;
        _trip = trip;
        _loading = false;
      });
    } catch (e) {
      debugPrint('[ROUTE] load failed: $e');
      String msg = 'Could not load the route. Please try again.';
      if (e is DioException) {
        debugPrint(
            '[ROUTE] status=${e.response?.statusCode} body=${e.response?.data}');
        final data = e.response?.data;
        if (data is Map && data['message'] != null) {
          msg = data['message'].toString();
        } else if (e.response?.statusCode != null) {
          msg = 'Could not load the route (error ${e.response!.statusCode}).';
        }
      } else if (e is Exception) {
        msg = e.toString().replaceFirst('Exception: ', '');
      }
      if (!mounted) return;
      setState(() {
        _error = msg;
        _loading = false;
      });
    }
  }

  static List<dynamic> _findList(dynamic d) {
    if (d is List) return d;
    if (d is Map) {
      for (final k in const [
        'route',
        'data',
        'logs',
        'locations',
        'locationLogs',
        'points',
        'history',
        'locationHistory',
      ]) {
        final v = d[k];
        if (v is List) return v;
        if (v is Map) {
          final inner = _findList(v);
          if (inner.isNotEmpty) return inner;
        }
      }
    }
    return const [];
  }

  static double? _num(dynamic v) =>
      v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

  static _Pt? _parsePoint(dynamic raw) {
    if (raw is! Map) return null;
    double? lat, lng;

    final loc = raw['location'] ?? raw['coordinates'];
    if (raw['lat'] != null || raw['latitude'] != null) {
      lat = _num(raw['lat'] ?? raw['latitude']);
      lng = _num(raw['lng'] ?? raw['lon'] ?? raw['longitude']);
    } else if (loc is Map) {
      if (loc['coordinates'] is List &&
          (loc['coordinates'] as List).length >= 2) {
        final c = loc['coordinates'] as List; // GeoJSON = [lng, lat]
        lng = _num(c[0]);
        lat = _num(c[1]);
      } else {
        lat = _num(loc['lat'] ?? loc['latitude']);
        lng = _num(loc['lng'] ?? loc['lon'] ?? loc['longitude']);
      }
    } else if (loc is List && loc.length >= 2) {
      lng = _num(loc[0]);
      lat = _num(loc[1]);
    }
    if (lat == null || lng == null || lat.abs() > 90 || lng.abs() > 180) {
      return null;
    }

    final t = DateTime.tryParse(
        '${raw['timestamp'] ?? raw['createdAt'] ?? raw['time'] ?? ''}')
        ?.toLocal();
    return _Pt(LatLng(lat, lng), t, _num(raw['speed']), _num(raw['accuracy']));
  }

  // ── derived ───────────────────────────────────────────────────────────────
  List<_Pt> get _pts {
    if (!_hideLowAccuracy) return _all;
    final good = _all
        .where((p) => p.accuracy == null || p.accuracy! <= _maxGoodAccuracy)
        .toList();
    return good.length >= 2 ? good : _all;
  }

  double _routeKm(List<_Pt> pts) {
    const d = Distance();
    var m = 0.0;
    for (var i = 1; i < pts.length; i++) {
      m += d.as(LengthUnit.Meter, pts[i - 1].pos, pts[i].pos);
    }
    return m / 1000;
  }

  // ── replay ────────────────────────────────────────────────────────────────
  void _togglePlay() {
    final n = _pts.length;
    if (_playing) {
      _timer?.cancel();
      setState(() => _playing = false);
      return;
    }
    if (n < 2) return;
    if (_idx >= n - 1) _idx = 0;
    final base = max(1, (n / 120).ceil()); // whole trip ≈ 18 s at 1×
    _timer = Timer.periodic(const Duration(milliseconds: 150), (t) {
      final step = base * _speeds[_speedIdx];
      if (_idx + step >= n - 1) {
        t.cancel();
        setState(() {
          _idx = n - 1;
          _playing = false;
        });
      } else {
        setState(() => _idx += step);
      }
    });
    setState(() => _playing = true);
  }

  // ── UI ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return _wrap(const Center(child: CircularProgressIndicator(color: _RC.pri)));
    }
    if (_error != null) {
      return _wrap(
        _message(
          Icons.error_outline,
          _error!,
          action: _retryButton('Retry'),
        ),
      );
    }
    final pts = _pts;
    if (pts.length < 2) {
      final extra =
      _unexpected != null ? '\n\n(Response keys: $_unexpected)' : '';
      return _wrap(
        _message(
          Icons.route_outlined,
          pts.isEmpty
              ? 'No location points were recorded for this trip.$extra'
              : 'Only one location point was recorded for this trip.',
          action: _retryButton('Reload'),
        ),
      );
    }

    final embedded = widget.mapHeight != null;
    final mapCard = Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      decoration: _RC.card(),
      clipBehavior: Clip.antiAlias,
      child: _map(pts),
    );
    final panel = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _replayCard(pts),
          const SizedBox(height: 12),
          _statsCard(pts),
        ],
      ),
    );

    final body = embedded
        ? Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: widget.mapHeight, child: mapCard),
        panel,
      ],
    )
        : Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(flex: 5, child: mapCard),
        // Panel scrolls if the phone is too small to show it all.
        Flexible(
          flex: 4,
          fit: FlexFit.loose,
          child: SingleChildScrollView(child: panel),
        ),
      ],
    );
    return _wrap(body);
  }

  Widget _wrap(Widget child) {
    // Embedded loading/error states need a bounded height.
    if (widget.mapHeight != null &&
        (_loading || _error != null || _pts.length < 2)) {
      return SizedBox(height: widget.mapHeight, child: child);
    }
    return child;
  }

  Widget _retryButton(String label) => TextButton.icon(
    onPressed: _load,
    style: TextButton.styleFrom(foregroundColor: _RC.pri),
    icon: const Icon(Icons.refresh),
    label: Text(label),
  );

  // Round marker with white ring + shadow (like the prototype's dark bus dot).
  Widget _dot(Color color, IconData icon, {double size = 30}) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 3),
      boxShadow: [
        BoxShadow(
            color: Colors.black.withOpacity(.25),
            blurRadius: 6,
            offset: const Offset(0, 2)),
      ],
    ),
    child: Icon(icon, color: Colors.white, size: size * .5),
  );

  Widget _map(List<_Pt> pts) {
    final points = pts.map((p) => p.pos).toList();
    final spread = points.any((p) => p != points.first);
    final curIdx = min(_idx, pts.length - 1);
    final cur = pts[curIdx];

    return FlutterMap(
      key: ValueKey('route-${_tripId}-$_hideLowAccuracy-${points.length}'),
      options: MapOptions(
        initialCenter: points.first,
        initialZoom: 16,
        initialCameraFit: spread
            ? CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: const EdgeInsets.all(48),
        )
            : null,
      ),
      children: [
        TileLayer(
          urlTemplate: _tileUrl,
          userAgentPackageName: 'com.school_app.app',
        ),
        PolylineLayer(
          polylines: [
            // Whole route: indigo line with a white outline so it pops.
            Polyline(
              points: points,
              strokeWidth: 5,
              color: _RC.pri,
              borderStrokeWidth: 2.5,
              borderColor: Colors.white,
              strokeCap: StrokeCap.round,
              strokeJoin: StrokeJoin.round,
            ),
            // Part already replayed.
            if (curIdx > 0)
              Polyline(
                points: points.sublist(0, curIdx + 1),
                strokeWidth: 5,
                color: _RC.pri2,
                borderStrokeWidth: 2.5,
                borderColor: Colors.white,
                strokeCap: StrokeCap.round,
                strokeJoin: StrokeJoin.round,
              ),
          ],
        ),
        MarkerLayer(
          markers: [
            Marker(
              point: points.first,
              width: 30,
              height: 30,
              child: _dot(_RC.em, Icons.play_arrow_rounded),
            ),
            Marker(
              point: points.last,
              width: 30,
              height: 30,
              child: _dot(_RC.ro, Icons.flag_rounded),
            ),
            Marker(
              point: cur.pos,
              width: 38,
              height: 38,
              child: _dot(_RC.ink, Icons.directions_bus_rounded, size: 38),
            ),
          ],
        ),
        RichAttributionWidget(
          alignment: AttributionAlignment.bottomLeft,
          attributions: [
            TextSourceAttribution('OpenStreetMap contributors'),
          ],
        ),
      ],
    );
  }

  Widget _legendItem(Color c, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 14,
        height: 4,
        decoration:
        BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
      ),
      const SizedBox(width: 6),
      Text(label,
          style: const TextStyle(
              fontSize: 12, fontWeight: FontWeight.w600, color: _RC.ink2)),
    ],
  );

  Widget _replayCard(List<_Pt> pts) {
    final i = min(_idx, pts.length - 1);
    final cur = pts[i];
    final tf = DateFormat('hh:mm:ss a');
    final label = [
      'Ping ${i + 1} of ${pts.length}',
      if (cur.time != null) tf.format(cur.time!),
      if (cur.speedMps != null)
        '${(cur.speedMps! * 3.6).toStringAsFixed(0)} km/h',
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: _RC.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Tooltip(
                message: _playing ? 'Pause' : 'Replay',
                child: Material(
                  color: Colors.transparent,
                  child: Ink(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: _RC.gradient,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                            color: _RC.pri.withOpacity(.4),
                            blurRadius: 14,
                            spreadRadius: -4,
                            offset: const Offset(0, 6)),
                      ],
                    ),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _togglePlay,
                      child: Icon(
                        _playing
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 5,
                    activeTrackColor: _RC.pri,
                    inactiveTrackColor: const Color(0xFFDBEAFE),
                    thumbColor: _RC.pri,
                    overlayColor: _RC.pri.withOpacity(.12),
                    thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 9),
                  ),
                  child: Slider(
                    value: i.toDouble(),
                    min: 0,
                    max: (pts.length - 1).toDouble(),
                    onChanged: (v) => setState(() => _idx = v.round()),
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(
                        () => _speedIdx = (_speedIdx + 1) % _speeds.length),
                child: Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: _RC.priSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('${_speeds[_speedIdx]}×',
                      style: const TextStyle(
                          color: _RC.pri,
                          fontWeight: FontWeight.w800,
                          fontSize: 13)),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 4, top: 2),
            child: Text(label,
                style: const TextStyle(fontSize: 12.5, color: _RC.mute)),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _legendItem(_RC.pri, 'Route'),
              _legendItem(_RC.pri2, 'Replayed'),
              _legendItem(_RC.em, 'Start'),
              _legendItem(_RC.ro, 'End'),
              _legendItem(_RC.ink, 'Bus'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tile(String label, String value) => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
    decoration: BoxDecoration(
      color: _RC.head,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: .3,
                color: _RC.mute)),
        const SizedBox(height: 3),
        Text(value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w800,
                color: _RC.ink)),
      ],
    ),
  );

  Widget _statsCard(List<_Pt> pts) {
    final tf = DateFormat('dd MMM, hh:mm a');
    final startT =
        DateTime.tryParse('${_trip?['tripStartedAt'] ?? ''}')?.toLocal() ??
            pts.first.time;
    final endT =
        DateTime.tryParse('${_trip?['tripEndedAt'] ?? ''}')?.toLocal() ??
            pts.last.time;
    final dur =
    (startT != null && endT != null) ? endT.difference(startT) : null;
    final speeds = pts.map((p) => p.speedMps).whereType<double>().toList();
    final maxKmh = speeds.isEmpty ? null : speeds.reduce(max) * 3.6;
    final tracked = _num(_trip?['trackedKm']);
    final status = _trip?['tripStatus']?.toString();
    final km = _routeKm(pts);

    final tiles = <Widget>[
      _tile('Route length', '${km.toStringAsFixed(2)} km'),
      if (tracked != null)
        _tile('Tracked km (server)', '${tracked.toStringAsFixed(2)} km'),
      if (startT != null) _tile('Started', tf.format(startT)),
      if (endT != null) _tile('Last point', tf.format(endT)),
      if (dur != null)
        _tile('Duration', '${dur.inHours} h ${dur.inMinutes.remainder(60)} min'),
      if (maxKmh != null) _tile('Max speed', '${maxKmh.toStringAsFixed(0)} km/h'),
      _tile('Points', '${pts.length} of ${_all.length}'),
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _RC.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: _RC.gradient,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(Icons.insights_rounded,
                    color: Colors.white, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Trip summary',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: _RC.ink)),
                    Text('${km.toStringAsFixed(2)} km · ${pts.length} pings',
                        style:
                        const TextStyle(fontSize: 12.5, color: _RC.mute)),
                  ],
                ),
              ),
              if (status != null && status.isNotEmpty)
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: status == 'ongoing' ? _RC.emSoft : _RC.head,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    status[0].toUpperCase() + status.substring(1),
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: status == 'ongoing' ? _RC.em : _RC.ink2),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, c) {
            final w = (c.maxWidth - 8) / 2;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: tiles.map((t) => SizedBox(width: w, child: t)).toList(),
            );
          }),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
            decoration: BoxDecoration(
              color: _RC.head,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Hide low-accuracy points (over 50 m)',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _RC.ink2),
                  ),
                ),
                Switch(
                  value: _hideLowAccuracy,
                  activeColor: Colors.white,
                  activeTrackColor: _RC.pri,
                  onChanged: (v) {
                    _timer?.cancel();
                    setState(() {
                      _hideLowAccuracy = v;
                      _idx = 0;
                      _playing = false;
                    });
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _message(IconData icon, String text, {Widget? action}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: _StateCard(icon: icon, text: text, action: action),
      ),
    );
  }
}