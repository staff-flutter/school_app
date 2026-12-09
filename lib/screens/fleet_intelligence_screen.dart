import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:school_app/controllers/fleet_intelligence_controller.dart';
import 'package:school_app/controllers/school_controller.dart';
import 'package:school_app/controllers/transport_controller.dart'; // VERIFY PATH (TransportController file)
import 'transport_ui.dart';

/// Fleet Intelligence — APIs 270 to 273. School comes from SchoolController.
class FleetIntelligenceScreen extends StatefulWidget {
  const FleetIntelligenceScreen({super.key});

  @override
  State<FleetIntelligenceScreen> createState() => _FleetIntelligenceScreenState();
}

class _FleetIntelligenceScreenState extends State<FleetIntelligenceScreen> {
  late final FleetIntelligenceController c;
  late final SchoolController sc;
  late final TransportController tc;
  Worker? _schoolWorker;
  String? get _sid => sc.selectedSchool.value?.id;
  String _range = 'week';

  // id → readable label, filled from the bus / driver dropdown APIs
  final Map<String, String> _busLabels = {};
  final Map<String, String> _driverLabels = {};

  @override
  void initState() {
    super.initState();
    c = Get.isRegistered<FleetIntelligenceController>()
        ? Get.find<FleetIntelligenceController>()
        : Get.put(FleetIntelligenceController());
    tc = Get.isRegistered<TransportController>() ? Get.find<TransportController>() : Get.put(TransportController());
    sc = Get.find<SchoolController>();
    if (_sid == null) sc.getAllSchools();
    _schoolWorker = ever(sc.selectedSchool, (_) => _load());
    _load();
  }

  @override
  void dispose() {
    _schoolWorker?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final id = _sid;
    if (id == null) return;
    await Future.wait([c.loadAll(id, rangeType: _range), _loadNames(id)]);
  }

  Future<void> _loadNames(String schoolId) async {
    await Future.wait([tc.getBusDropdown(schoolId), tc.getDriverDropdown(schoolId)]);
    _busLabels.clear();
    _driverLabels.clear();
    for (final b in tc.busDropdown) {
      final id = (b['_id'] ?? b['id'])?.toString();
      if (id == null) continue;
      final busNo = b['busNumber'] ?? b['name'];
      final reg = b['registrationNo'] ?? b['registrationNumber'];
      _busLabels[id] = (b['label']?.toString() ?? [busNo, reg].where((e) => e != null).join(' · ')).trim();
    }
    for (final d in tc.driverDropdown) {
      final id = (d['_id'] ?? d['id'])?.toString();
      if (id == null) continue;
      _driverLabels[id] = (d['userName'] ?? d['name'] ?? d['label'] ?? '').toString();
    }
    if (mounted) setState(() {});
  }

  // ── tolerant field readers (shape of 271 / 273 rows is not in the PDF) ─────
  dynamic _pick(Map m, List<String> keys) {
    for (final k in keys) {
      if (m[k] != null) return m[k];
    }
    return null;
  }

  String _label(dynamic v, Map<String, String> lookup, String fallbackPrefix) {
    if (v == null) return 'Unassigned';
    if (v is Map) {
      final id = (v['_id'] ?? v['id'])?.toString();
      if (id != null && lookup[id] != null && lookup[id]!.isNotEmpty) return lookup[id]!;
      final n = v['busNumber'] ?? v['userName'] ?? v['name'];
      final r = v['registrationNo'];
      if (n != null) return r != null ? '$n · $r' : '$n';
      return id == null ? 'Unassigned' : '$fallbackPrefix …${id.substring(id.length > 4 ? id.length - 4 : 0)}';
    }
    final s = v.toString();
    if (lookup[s] != null && lookup[s]!.isNotEmpty) return lookup[s]!;
    if (RegExp(r'^[a-f0-9]{24}$').hasMatch(s)) return '$fallbackPrefix …${s.substring(20)}';
    return s;
  }

  String _fmt(dynamic v, {int d = 1}) {
    if (v is num) return d == 0 ? v.round().toString() : v.toStringAsFixed(d);
    return v?.toString() ?? '-';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TUi.bg,
      appBar: TUi.appBar('Fleet Intelligence', actions: [
        IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
      ]),
      body: Obx(() => sc.selectedSchool.value == null
          ? const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Select a school first to view fleet intelligence.', textAlign: TextAlign.center),
          ))
          : RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _header(),
            const SizedBox(height: 14),
            _kpis(),
            const SizedBox(height: 14),
            _comparison(),
            const SizedBox(height: 14),
            _discrepancy(),
            const SizedBox(height: 14),
            _watchlist(),
            const SizedBox(height: 24),
          ],
        ),
      )),
    );
  }

  // ── header + range toggle ───────────────────────────────────────────────────
  Widget _header() => TUi.card(
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TUi.sectionHeader(Icons.insights_rounded, 'Fleet overview',
          subtitle: 'Route history, trip patterns, discrepancies and a watchlist.'),
      const SizedBox(height: 14),
      Row(children: [
        TUi.chip('Week', _range == 'week', () => _setRange('week')),
        TUi.chip('Month', _range == 'month', () => _setRange('month')),
      ]),
    ]),
  );

  void _setRange(String r) {
    if (_range == r) return;
    setState(() => _range = r);
    _load();
  }

  // ── KPI cards (270) — vertical layout, no overflow ─────────────────────────
  Widget _kpis() => Obx(() {
    final k = c.kpis.value ?? {};
    Widget tile(IconData i, Color col, String label, String value) => Expanded(
      child: TUi.card(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TUi.iconBadge(i, color: col, size: 34),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: TUi.ink)),
          ),
          const SizedBox(height: 2),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: TUi.mute, fontWeight: FontWeight.w600)),
        ]),
      ),
    );
    return Column(children: [
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          tile(Icons.route_rounded, TUi.blue, 'GPS distance', '${_fmt(k['totalGpsKm'])} km'),
          const SizedBox(width: 10),
          tile(Icons.explore_rounded, TUi.green, 'Trips logged', _fmt(k['tripsLogged'], d: 0)),
        ]),
      ),
      const SizedBox(height: 10),
      IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          tile(Icons.straighten_rounded, TUi.amber, 'Avg km / trip', _fmt(k['avgKmPerTrip'])),
          const SizedBox(width: 10),
          tile(Icons.flag_rounded, TUi.rose, 'Km flags', _fmt(c.discrepancyFlaggedCount.value, d: 0)),
        ]),
      ),
    ]);
  });

  // ── odometer vs GPS (272) ──────────────────────────────────────────────────
  Widget _comparison() => Obx(() {
    final s = c.kmComparison.value ?? {};
    final run = (s['totalKmRun'] as num?)?.toDouble() ?? 0;
    final tracked = (s['totalTrackedKm'] as num?)?.toDouble() ?? 0;
    final maxV = run > tracked ? run : tracked;
    final gap = tracked > 0 ? (run - tracked) / tracked * 100 : 0.0;
    final bad = gap.abs() > (c.discrepancyThresholdPct.value ?? 10);
    return TUi.card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TUi.sectionHeader(Icons.compare_arrows_rounded, 'Odometer vs GPS',
            subtitle: 'Driver-entered km against GPS-tracked km'),
        const SizedBox(height: 16),
        _bar('Odometer (entered)', run, maxV, TUi.rose),
        const SizedBox(height: 12),
        _bar('GPS tracked', tracked, maxV, TUi.blue),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: TUi.statTile('Gap', '${gap.toStringAsFixed(1)}%', color: bad ? TUi.rose : TUi.green)),
          const SizedBox(width: 10),
          Expanded(child: TUi.statTile('Trips compared', _fmt(s['tripsCompared'], d: 0))),
        ]),
      ]),
    );
  });

  Widget _bar(String label, double v, double max, Color color) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
        Text('${v.toStringAsFixed(1)} km', style: const TextStyle(fontSize: 12.5, color: TUi.mute, fontWeight: FontWeight.w600)),
      ]),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: LinearProgressIndicator(
            value: max > 0 ? v / max : 0, minHeight: 12, color: color, backgroundColor: color.withOpacity(.12)),
      ),
    ],
  );

  // ── discrepancy list (271) ─────────────────────────────────────────────────
  Widget _discrepancy() => Obx(() {
    final rows = c.kmDiscrepancy.whereType<Map>().take(20).toList();
    return TUi.card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TUi.sectionHeader(Icons.rule_rounded, 'Km discrepancy',
            color: TUi.amber,
            subtitle: c.discrepancyThresholdPct.value == null
                ? 'Trips where odometer and GPS km differ'
                : 'Flagged when gap is above ${c.discrepancyThresholdPct.value}%',
            trailing: TUi.pill('${c.discrepancyFlaggedCount.value} flagged', TUi.rose)),
        const SizedBox(height: 12),
        if (rows.isEmpty)
          _empty(Icons.check_circle_rounded, TUi.green, 'No trips to compare in this range.')
        else
          for (final r in rows) _discRow(r),
      ]),
    );
  });

  Widget _discRow(Map r) {
    final flagged = r['flagged'] == true;
    final col = flagged ? TUi.rose : TUi.green;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: TUi.tint, borderRadius: BorderRadius.circular(10)),
      child: Row(children: [
        TUi.iconBadge(Icons.directions_bus_rounded, color: col, size: 32),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_label(_pick(r, ['busId', 'bus', 'busNumber']), _busLabels, 'Bus'),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('GPS ${_fmt(_pick(r, ['gpsKm', 'trackedKm']))} km · Odo ${_fmt(_pick(r, ['kmRun', 'odometerKm']))} km',
                style: const TextStyle(fontSize: 11.5, color: TUi.mute)),
          ]),
        ),
        TUi.pill(_pick(r, ['discrepancyPct', 'gapPct']) == null ? '-' : '${_fmt(_pick(r, ['discrepancyPct', 'gapPct']))}%', col),
      ]),
    );
  }

  // ── watchlist (273) ────────────────────────────────────────────────────────
  Widget _watchlist() => Obx(() {
    final rows = c.watchlist.whereType<Map>().toList();
    return TUi.card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TUi.sectionHeader(Icons.flag_rounded, 'Watchlist',
            color: TUi.rose, subtitle: 'Buses and drivers ranked by risk: mileage deviation and efficiency gap.'),
        const SizedBox(height: 12),
        if (rows.isEmpty)
          _empty(Icons.verified_rounded, TUi.green, 'Nothing to watch in this range.')
        else
          for (var i = 0; i < rows.length; i++) _watchRow(i + 1, rows[i]),
      ]),
    );
  });

  Widget _watchRow(int rank, Map r) {
    final risk = _pick(r, ['riskScore', 'risk', 'provisionalRisk']);
    final n = risk is num ? risk : null;
    final col = n == null ? TUi.mute : n >= 70 ? TUi.rose : n >= 40 ? TUi.amber : TUi.green;
    final gps = _pick(r, ['gpsKmPerLitre', 'gpsKmpl']);
    final odo = _pick(r, ['odometerKmPerLitre', 'odoKmpl']);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: TUi.tint, borderRadius: BorderRadius.circular(10)),
      child: Row(children: [
        CircleAvatar(
            radius: 15,
            backgroundColor: TUi.blue,
            child: Text('$rank', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 11.5))),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_label(_pick(r, ['bus', 'busId', 'busNumber']), _busLabels, 'Bus'),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(_label(_pick(r, ['driver', 'driverId', 'driverName']), _driverLabels, 'Driver'),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: TUi.mute)),
            if (gps != null || odo != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('GPS ${_fmt(gps)} · Odo ${_fmt(odo)} km/L', style: const TextStyle(fontSize: 11, color: TUi.mute)),
              ),
          ]),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: col.withOpacity(.14), borderRadius: BorderRadius.circular(20)),
          child: Text(risk?.toString() ?? '-', style: TextStyle(color: col, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }

  Widget _empty(IconData i, Color col, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 14),
    child: Row(children: [
      Icon(i, color: col, size: 20),
      const SizedBox(width: 8),
      Expanded(child: Text(text, style: const TextStyle(color: TUi.mute))),
    ]),
  );
}