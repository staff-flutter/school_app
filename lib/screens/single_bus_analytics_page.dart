import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'package:school_app/controllers/auth_controller.dart';
import 'package:school_app/controllers/bus_analytics_controller.dart'; // adjust path
import 'package:school_app/controllers/school_controller.dart';
import 'package:school_app/controllers/transport_controller.dart';

/// Analytics for ONE bus: Daily Trip Log (209B) + Fuel Log (214B).
///
/// Like LiveTripPage, it takes no constructor params: schoolId comes from the
/// logged-in user (or the selected school for a correspondent), and the bus is
/// picked from the bus dropdown (8-bus dropdown API) with the last pick
/// remembered per school. Register as a normal GetPage route.
///
/// The API doc does not describe the analytics response, so the body is
/// rendered generically (KPI cards / bars / rows). Share a sample JSON and the
/// cards can be tuned to exact fields.
class SingleBusAnalyticsPage extends StatefulWidget {
  const SingleBusAnalyticsPage({super.key});

  @override
  State<SingleBusAnalyticsPage> createState() => _SingleBusAnalyticsPageState();
}

class _SingleBusAnalyticsPageState extends State<SingleBusAnalyticsPage> {
  static const Color _accentBlue = Color(0xFF2563EB);
  static const Color _borderColor = Color(0xFFE2E8F0);
  static const Color _surfaceBg = Color(0xFFF8FAFC);

  final AuthController _auth = Get.find<AuthController>();
  final TransportController _transport = Get.find<TransportController>();
  final GetStorage _box = GetStorage();
  late final BusAnalyticsController _c;

  SchoolController? get _school =>
      Get.isRegistered<SchoolController>() ? Get.find<SchoolController>() : null;

  String? _busId;
  String? _busLabel;
  final List<Worker> _workers = [];

  // Same rule as LiveTripPage / DailyTripLogDirectoryScreen.
  String? get _schoolId {
    final role = _auth.user.value?.role.toLowerCase() ?? '';
    if (role == 'correspondent') return _school?.selectedSchool.value?.id;
    return _auth.user.value?.schoolId;
  }

  String get _storageKey => 'bus_analytics_bus_${_schoolId ?? ''}';

  @override
  void initState() {
    super.initState();
    _c = Get.put(BusAnalyticsController());
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadBuses());

    if (_school != null) {
      _workers.add(ever(_school!.selectedSchool, (_) {
        if (mounted) _loadBuses();
      }));
    }
    _workers.add(ever(_auth.user, (_) {
      if (mounted) _loadBuses();
    }));
  }

  @override
  void dispose() {
    for (final w in _workers) {
      w.dispose();
    }
    Get.delete<BusAnalyticsController>();
    super.dispose();
  }

  // busNumber can be null and two buses can share a number, so show both.
  String _labelOf(Map b) {
    final number = b['busNumber']?.toString().trim() ?? '';
    final reg = b['registrationNo']?.toString().trim() ?? '';
    if (number.isNotEmpty && reg.isNotEmpty) return '$number · $reg';
    return number.isNotEmpty ? number : (reg.isNotEmpty ? reg : 'Bus');
  }

  Future<void> _loadBuses() async {
    final s = _schoolId;
    if (s == null || s.isEmpty) return;
    await _transport.getBusDropdown(s);
    if (!mounted) return;

    // Restore last pick; otherwise auto-select when there is only one bus.
    final buses = _transport.busDropdown;
    final wanted = _box.read<String>(_storageKey);
    final match = buses.firstWhereOrNull((b) => b['_id']?.toString() == wanted) ??
        (buses.length == 1 ? buses.first : null);
    setState(() {
      _busId = match?['_id']?.toString();
      _busLabel = match == null ? null : _labelOf(match);
    });
    if (_busId != null) _c.load(_busId!);
  }

  void _onPick(String? v, List<Map<String, dynamic>> buses) {
    if (v == null) return;
    final b = buses.firstWhere((x) => x['_id']?.toString() == v);
    _box.write(_storageKey, v);
    setState(() {
      _busId = v;
      _busLabel = _labelOf(b);
    });
    _c.load(v);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: _surfaceBg,
        appBar: AppBar(
          backgroundColor: _accentBlue,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          toolbarHeight: 48,
          title: const Text('Bus Analytics',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          actions: [
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh),
              onPressed: () => _busId == null ? _loadBuses() : _c.load(_busId!),
            ),
          ],
          bottom: TabBar(
            indicatorColor: Colors.white,
            indicatorWeight: 3,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            labelStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            tabs: const [
              Tab(
                height: 38,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.route, size: 18),
                  SizedBox(width: 6),
                  Text('Trip Log'),
                ]),
              ),
              Tab(
                height: 38,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.local_gas_station, size: 18),
                  SizedBox(width: 6),
                  Text('Fuel Log'),
                ]),
              ),
            ],
          ),
        ),
        body: SafeArea(
          child: Obx(() {
            final schoolId = _schoolId;
            if (schoolId == null || schoolId.isEmpty) {
              return const Center(
                  child: CircularProgressIndicator(color: _accentBlue));
            }
            final buses = _transport.busDropdown.toList();
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: _pickerCard(buses),
                ),
                Expanded(child: _body()),
              ],
            );
          }),
        ),
      ),
    );
  }

  Widget _body() {
    if (_busId == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Select a bus to see its analytics.',
              style: TextStyle(color: Colors.black54, fontSize: 13)),
        ),
      );
    }
    return Obx(() {
      if (_c.isLoading.value) {
        return const Center(child: CircularProgressIndicator(color: _accentBlue));
      }
      return TabBarView(children: [
        _Section(
            data: _c.tripData.value,
            error: _c.tripError.value,
            onRefresh: () => _c.load(_busId!)),
        _Section(
            data: _c.fuelData.value,
            error: _c.fuelError.value,
            onRefresh: () => _c.load(_busId!)),
      ]);
    });
  }

  Widget _pickerCard(List<Map<String, dynamic>> buses) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor),
        boxShadow: const [
          BoxShadow(color: Color(0x0D0F172A), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      child: DropdownButtonFormField<String>(
        value: buses.any((b) => b['_id']?.toString() == _busId) ? _busId : null,
        isExpanded: true,
        isDense: true,
        style: const TextStyle(
            fontSize: 14, color: Colors.black87, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          isDense: true,
          prefixIcon: const Icon(Icons.directions_bus_rounded,
              color: _accentBlue, size: 20),
          filled: true,
          fillColor: _surfaceBg,
          contentPadding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _borderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _accentBlue, width: 1.5),
          ),
        ),
        hint: Text(buses.isEmpty ? 'No buses found' : 'Select a bus',
            style: const TextStyle(fontSize: 13)),
        items: buses
            .map((b) => DropdownMenuItem(
          value: b['_id']?.toString(),
          child: Text(_labelOf(b),
              style: const TextStyle(fontSize: 14),
              overflow: TextOverflow.ellipsis),
        ))
            .toList(),
        onChanged: (v) => _onPick(v, buses),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Presentation layer. The analytics response is rendered by shape:
//   scalar fields            -> hero card + KPI cards (icon, colour and unit
//                               are picked from the field name)
//   nested maps              -> titled KPI groups
//   lists with label+number  -> animated bar chart (metric chips if several)
//   other lists              -> plain row cards
// ═════════════════════════════════════════════════════════════════════════════

const Color _ink = Color(0xFF0F172A);
const Color _muted = Color(0xFF64748B);
const Color _line = Color(0xFFE2E8F0);
const Color _blue = Color(0xFF2563EB);

const List<String> _mon = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

/// "maxKmInADay" -> "Max km in a day"
String _humanize(String k) {
  var s = k
      .replaceAll('_', ' ')
      .replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]} ${m[2]}')
      .replaceAllMapped(RegExp(r'([A-Z]+)([A-Z][a-z])'), (m) => '${m[1]} ${m[2]}')
      .trim()
      .toLowerCase();
  return s.isEmpty ? k : s[0].toUpperCase() + s.substring(1);
}

bool _isScalar(dynamic v) => v is num || v is String || v is bool;
bool _hidden(String k) => k == '_id' || k == 'id' || k == '__v' || k.endsWith('Id');

/// 1234567.5 -> 12,34,567.50 (Indian grouping)
String _group(num v) {
  final neg = v < 0;
  final a = v.abs();
  final s = a == a.roundToDouble() ? a.toStringAsFixed(0) : a.toStringAsFixed(2);
  final parts = s.split('.');
  var i = parts[0];
  if (i.length > 3) {
    final last3 = i.substring(i.length - 3);
    final rest = i
        .substring(0, i.length - 3)
        .replaceAllMapped(RegExp(r'(\d)(?=(\d\d)+$)'), (m) => '${m[1]},');
    i = '$rest,$last3';
  }
  return '${neg ? '-' : ''}$i${parts.length > 1 ? '.${parts[1]}' : ''}';
}

String _compact(num v) {
  final a = v.abs();
  String t(double x) => x == x.roundToDouble() ? x.toStringAsFixed(0) : x.toStringAsFixed(1);
  if (a >= 10000000) return '${t(v / 10000000)}Cr';
  if (a >= 100000) return '${t(v / 100000)}L';
  if (a >= 1000) return '${t(v / 1000)}k';
  return a == a.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
}

/// "2026-12-03" -> "03 Dec", "2026-12" -> "Dec ’26"
String _prettyLabel(String s) {
  final d = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
  if (d != null) {
    final m = int.tryParse(d[2]!) ?? 0;
    if (m >= 1 && m <= 12) return '${d[3]} ${_mon[m - 1]}';
  }
  final mo = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(s);
  if (mo != null) {
    final m = int.tryParse(mo[2]!) ?? 0;
    if (m >= 1 && m <= 12) return '${_mon[m - 1]} ’${mo[1]!.substring(2)}';
  }
  return s;
}

/// "2026-12-01T00:00:00.000Z" -> "01 Dec 2026" (date part only, no timezone shift)
String? _prettyDate(String s, {bool withYear = true}) {
  final d = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(T|$)').firstMatch(s);
  if (d == null) return null;
  final m = int.tryParse(d[2]!) ?? 0;
  if (m < 1 || m > 12) return null;
  return '${d[3]} ${_mon[m - 1]}${withYear ? ' ${d[1]}' : ''}';
}

class _Meta {
  final IconData icon;
  final Color color;
  final String prefix;
  final String suffix;
  const _Meta(this.icon, this.color, {this.prefix = '', this.suffix = ''});
}

/// Icon, colour and unit from the field name.
_Meta _metaFor(String key) {
  final k = key.toLowerCase();
  final perLitre = k.contains('liter') || k.contains('litre');
  if (RegExp(r'amount|cost|price|expense|spend|spent|fare').hasMatch(k)) {
    return _Meta(Icons.currency_rupee_rounded, const Color(0xFF059669),
        prefix: '₹', suffix: perLitre ? ' /L' : '');
  }
  if (RegExp(r'mileage|kmpl|efficien').hasMatch(k)) {
    return const _Meta(Icons.speed_rounded, Color(0xFF8B5CF6), suffix: ' km/L');
  }
  if (perLitre || k.contains('quantity') || k.contains('fuel')) {
    return const _Meta(Icons.local_gas_station_rounded, Color(0xFF0EA5E9), suffix: ' L');
  }
  if (k.contains('km') || k.contains('distance')) {
    if (k.contains('avg') || k.contains('average')) {
      return const _Meta(Icons.analytics_rounded, Color(0xFF8B5CF6), suffix: ' km');
    }
    if (k.contains('max')) {
      return const _Meta(Icons.trending_up_rounded, Color(0xFFEF4444), suffix: ' km');
    }
    if (k.contains('min')) {
      return const _Meta(Icons.trending_down_rounded, Color(0xFF14B8A6), suffix: ' km');
    }
    return const _Meta(Icons.speed_rounded, _blue, suffix: ' km');
  }
  if (k.contains('trip') || k.contains('count') || k.contains('entries') || k.contains('logs')) {
    return const _Meta(Icons.route_rounded, Color(0xFFF59E0B));
  }
  if (k.contains('avg') || k.contains('average')) {
    return const _Meta(Icons.analytics_rounded, Color(0xFF8B5CF6));
  }
  if (k.contains('max')) return const _Meta(Icons.trending_up_rounded, Color(0xFFEF4444));
  if (k.contains('min')) return const _Meta(Icons.trending_down_rounded, Color(0xFF14B8A6));
  return const _Meta(Icons.insights_rounded, _blue);
}

Widget _valueText(String key, dynamic v,
    {required double size, required Color color, required Color unitColor}) {
  final meta = _metaFor(key);
  if (v is bool) {
    return Text(v ? 'Yes' : 'No',
        style: TextStyle(fontSize: size * .8, fontWeight: FontWeight.w800, color: color));
  }
  if (v is num) {
    return Text.rich(TextSpan(children: [
      if (meta.prefix.isNotEmpty)
        TextSpan(
            text: '${meta.prefix} ',
            style: TextStyle(fontSize: size * .7, fontWeight: FontWeight.w700, color: unitColor)),
      TextSpan(
          text: _group(v),
          style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, color: color, height: 1.1)),
      if (meta.suffix.isNotEmpty)
        TextSpan(
            text: meta.suffix,
            style: TextStyle(fontSize: size * .5, fontWeight: FontWeight.w600, color: unitColor)),
    ]));
  }
  final str = v.toString();
  return Text(_prettyDate(str) ?? _humanizeValue(str),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: size * .7, fontWeight: FontWeight.w700, color: color));
}

/// "month" -> "Month"
String _humanizeValue(String s) =>
    s.isEmpty || s.contains(' ') ? s : s[0].toUpperCase() + s.substring(1);

BoxDecoration _cardDeco() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(18),
  border: Border.all(color: _line),
  boxShadow: const [
    BoxShadow(color: Color(0x0F0F172A), blurRadius: 12, offset: Offset(0, 4)),
  ],
);

// ───────────────────────────── section ──────────────────────────────────────

class _Section extends StatelessWidget {
  final dynamic data;
  final String? error;
  final Future<void> Function() onRefresh;
  const _Section({required this.data, required this.error, required this.onRefresh});

  bool get _empty =>
      data == null || (data is Map && data.isEmpty) || (data is List && data.isEmpty);

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return _StateView(
        icon: Icons.cloud_off_rounded,
        color: const Color(0xFFE11D48),
        title: 'Could not load analytics',
        message: error!,
        action: OutlinedButton.icon(
          onPressed: onRefresh,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Try again'),
        ),
      );
    }
    if (_empty) {
      return const _StateView(
        icon: Icons.bar_chart_rounded,
        color: _blue,
        title: 'No data yet',
        message: 'Analytics will appear here once this bus has entries.',
      );
    }

    final children = <Widget>[];
    var i = 0;
    void add(Widget w) => children.add(_Reveal(index: i++, child: w));

    if (data is Map) {
      final m = Map<String, dynamic>.from(data as Map);
      final range = m.remove('range');
      if (range is Map) add(_RangeBanner(range: Map<String, dynamic>.from(range)));
      _collect(m, add, null, true);
    } else if (data is List) {
      add(_ListCard(title: 'Overview', items: data as List));
    }

    return RefreshIndicator(
      color: _blue,
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: children,
      ),
    );
  }
}

void _collect(Map<String, dynamic> m, void Function(Widget) add, String? title, bool top) {
  final scalars = <MapEntry<String, dynamic>>[];
  final nested = <MapEntry<String, dynamic>>[];
  final lists = <MapEntry<String, dynamic>>[];
  for (final e in m.entries) {
    if (_hidden(e.key)) continue;
    if (_isScalar(e.value)) {
      scalars.add(e);
    } else if (e.value is Map) {
      nested.add(e);
    } else if (e.value is List) {
      lists.add(e);
    }
  }
  // Trends (charts) first, so they are the first thing the user sees.
  final hasCharts = lists.any((e) => (e.value as List).isNotEmpty);
  for (final e in lists) {
    if ((e.value as List).isNotEmpty) add(_ListCard(title: _humanize(e.key), items: e.value as List));
  }
  // Then the summary boxes.
  if (scalars.isNotEmpty) {
    if (title != null) {
      add(_Heading(title));
    } else if (top && hasCharts) {
      add(const _Heading('Summary'));
    }
    add(_KpiBlock(entries: scalars, hero: top));
  }
  for (final e in nested) {
    // The selected bus is already shown in the picker above.
    if (top && e.key.toLowerCase() == 'bus') continue;
    _collect(Map<String, dynamic>.from(e.value as Map), add, _humanize(e.key), false);
  }
}

/// Fade + slide-up entrance, staggered by [index].
class _Reveal extends StatelessWidget {
  final int index;
  final Widget child;
  const _Reveal({required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + (index * 70).clamp(0, 420).toInt()),
      curve: Curves.easeOutCubic,
      builder: (_, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, (1 - v) * 18), child: c),
      ),
      child: Padding(padding: const EdgeInsets.only(bottom: 16), child: child),
    );
  }
}

class _StateView extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String message;
  final Widget? action;
  const _StateView(
      {required this.icon, required this.color, required this.title, required this.message, this.action});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(color: color.withOpacity(.1), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 32),
          ),
          const SizedBox(height: 14),
          Text(title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _ink)),
          const SizedBox(height: 6),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: _muted, height: 1.4)),
          if (action != null) ...[const SizedBox(height: 14), action!],
        ]),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(text,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _ink)),
  );
}

// ───────────────────────────── KPI cards ────────────────────────────────────

class _KpiBlock extends StatelessWidget {
  final List<MapEntry<String, dynamic>> entries;
  final bool hero;
  const _KpiBlock({required this.entries, required this.hero});

  @override
  Widget build(BuildContext context) {
    final rest = [...entries];
    final first = hero ? rest.removeAt(0) : null;
    final rows = <Widget>[];
    // Two per row, every card in a row the same height; a lone last card
    // keeps the same width as the others.
    for (var i = 0; i < rest.length; i += 2) {
      rows.add(IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: _KpiCard(entry: rest[i])),
          const SizedBox(width: 12),
          Expanded(child: i + 1 < rest.length ? _KpiCard(entry: rest[i + 1]) : const SizedBox()),
        ]),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (first != null) _HeroCard(entry: first),
      if (first != null && rows.isNotEmpty) const SizedBox(height: 12),
      for (var i = 0; i < rows.length; i++) ...[
        if (i > 0) const SizedBox(height: 12),
        rows[i],
      ],
    ]);
  }
}

class _HeroCard extends StatelessWidget {
  final MapEntry<String, dynamic> entry;
  const _HeroCard({required this.entry});

  @override
  Widget build(BuildContext context) {
    final meta = _metaFor(entry.key);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xFF2563EB), Color(0xFF1E40AF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x402563EB), blurRadius: 18, offset: Offset(0, 8)),
        ],
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_humanize(entry.key),
                style: const TextStyle(
                    color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            _valueText(entry.key, entry.value,
                size: 32, color: Colors.white, unitColor: Colors.white70),
          ]),
        ),
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
              color: Colors.white.withOpacity(.16), borderRadius: BorderRadius.circular(16)),
          child: Icon(meta.icon, color: Colors.white, size: 28),
        ),
      ]),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final MapEntry<String, dynamic> entry;
  const _KpiCard({required this.entry});

  @override
  Widget build(BuildContext context) {
    final meta = _metaFor(entry.key);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDeco(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
              color: meta.color.withOpacity(.12), borderRadius: BorderRadius.circular(11)),
          child: Icon(meta.icon, color: meta.color, size: 20),
        ),
        const SizedBox(height: 12),
        _valueText(entry.key, entry.value, size: 22, color: _ink, unitColor: _muted),
        const SizedBox(height: 4),
        Text(_humanize(entry.key),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontSize: 12.5, color: _muted, fontWeight: FontWeight.w600, height: 1.25)),
      ]),
    );
  }
}

/// Slim "period" strip: calendar icon, date range and a period pill.
class _RangeBanner extends StatelessWidget {
  final Map<String, dynamic> range;
  const _RangeBanner({required this.range});

  String? _find(String part) {
    for (final e in range.entries) {
      if (e.key.toLowerCase().contains(part) && e.value != null) return e.value.toString();
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final start = _find('start'), end = _find('end'), type = _find('type');
    final sd = start == null ? null : _prettyDate(start, withYear: false);
    final ed = end == null ? null : _prettyDate(end, withYear: false);
    final year = end == null ? '' : (RegExp(r'^\d{4}').firstMatch(end)?[0] ?? '');
    final startYear = start == null ? '' : (RegExp(r'^\d{4}').firstMatch(start)?[0] ?? '');
    String text;
    if (sd != null && ed != null) {
      text = startYear == year ? '$sd – $ed $year' : '$sd $startYear – $ed $year';
    } else {
      text = [start, end].whereType<String>().join(' – ');
    }
    const pretty = {
      'today': 'Today',
      'week': 'This week',
      'month': 'This month',
      'year': 'This year',
    };
    final pill = type == null ? null : (pretty[type.toLowerCase()] ?? _humanize(type));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Row(children: [
        const Icon(Icons.calendar_month_rounded, color: _blue, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: _ink)),
        ),
        if (pill != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: _blue, borderRadius: BorderRadius.circular(20)),
            child: Text(pill,
                style: const TextStyle(
                    color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
          ),
      ]),
    );
  }
}

// ───────────────────────────── trend charts ─────────────────────────────────

class _ListCard extends StatelessWidget {
  final String title;
  final List items;
  const _ListCard({required this.title, required this.items});

  @override
  Widget build(BuildContext context) {
    final rows = items.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    if (rows.isEmpty) return const SizedBox.shrink();

    const preferred = ['date', 'day', 'month', 'week', 'period', 'label', 'name', 'year'];
    final keys = rows.first.keys.where((k) => !_hidden(k)).toList();
    String? labelKey;
    for (final p in preferred) {
      final hit = keys.firstWhereOrNull((k) => k.toLowerCase() == p);
      if (hit != null) {
        labelKey = hit;
        break;
      }
    }
    labelKey ??= keys.firstWhereOrNull((k) => rows.first[k] is String);
    final numKeys = keys.where((k) => k != labelKey && rows.first[k] is num).take(4).toList();

    if (numKeys.isEmpty) return _RowsCard(title: title, rows: rows);
    return _TrendCard(title: title, rows: rows, labelKey: labelKey, numKeys: numKeys);
  }
}

class _TrendCard extends StatefulWidget {
  final String title;
  final List<Map<String, dynamic>> rows;
  final String? labelKey;
  final List<String> numKeys;
  const _TrendCard(
      {required this.title, required this.rows, required this.labelKey, required this.numKeys});

  @override
  State<_TrendCard> createState() => _TrendCardState();
}

class _TrendCardState extends State<_TrendCard> {
  int _sel = 0;

  String _label(Map<String, dynamic> r, int i) =>
      widget.labelKey == null ? '${i + 1}' : _prettyLabel(r[widget.labelKey]?.toString() ?? '');

  @override
  Widget build(BuildContext context) {
    final key = widget.numKeys[_sel];
    final meta = _metaFor(key);
    final rows = widget.rows;
    final values = rows.map((r) => (r[key] as num?)?.toDouble() ?? 0.0).toList();
    final peak = values.fold<double>(0, (a, b) => b > a ? b : a);
    final peakIdx = peak <= 0 ? -1 : values.indexOf(peak);
    final avg = values.isEmpty ? 0.0 : values.reduce((a, b) => a + b) / values.length;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: _cardDeco(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
                color: meta.color.withOpacity(.12), borderRadius: BorderRadius.circular(10)),
            child: Icon(Icons.bar_chart_rounded, color: meta.color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.title,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _ink)),
              Text(_humanize(key),
                  style: const TextStyle(fontSize: 12, color: _muted, fontWeight: FontWeight.w600)),
            ]),
          ),
        ]),
        if (widget.numKeys.length > 1) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (var i = 0; i < widget.numKeys.length; i++)
                ChoiceChip(
                  label: Text(_humanize(widget.numKeys[i]), style: const TextStyle(fontSize: 12)),
                  selected: _sel == i,
                  selectedColor: _metaFor(widget.numKeys[i]).color.withOpacity(.15),
                  onSelected: (_) => setState(() => _sel = i),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        _BarChart(
          key: ValueKey('$key-${rows.length}'),
          labels: [for (var i = 0; i < rows.length; i++) _label(rows[i], i)],
          values: values,
          color: meta.color,
          peakIndex: peakIdx,
        ),
        if (rows.length > 1) ...[
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: _StatPill(
                  label: 'Peak',
                  value: peakIdx < 0 ? '-' : _compactWithUnit(key, peak),
                  sub: peakIdx < 0 ? null : _label(rows[peakIdx], peakIdx),
                  color: meta.color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatPill(
                  label: 'Average', value: _compactWithUnit(key, avg), color: meta.color),
            ),
          ]),
        ],
      ]),
    );
  }
}

String _compactWithUnit(String key, num v) {
  final m = _metaFor(key);
  final s = v == v.roundToDouble() ? _group(v) : _group(double.parse(v.toStringAsFixed(1)));
  return '${m.prefix}$s${m.suffix}';
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  final String? sub;
  final Color color;
  const _StatPill({required this.label, required this.value, this.sub, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
        color: color.withOpacity(.08), borderRadius: BorderRadius.circular(12)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(sub == null ? label : '$label · $sub',
          style: const TextStyle(fontSize: 11.5, color: _muted, fontWeight: FontWeight.w600)),
      const SizedBox(height: 2),
      Text(value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: color)),
    ]),
  );
}

/// Animated vertical bars. Scrolls sideways (starting at the latest) when
/// there are too many bars to fit.
class _BarChart extends StatelessWidget {
  final List<String> labels;
  final List<double> values;
  final Color color;
  final int peakIndex;
  const _BarChart(
      {super.key,
        required this.labels,
        required this.values,
        required this.color,
        required this.peakIndex});

  static const double _barArea = 130;

  @override
  Widget build(BuildContext context) {
    final n = values.length;
    final maxV = values.fold<double>(0, (a, b) => b > a ? b : a);

    return LayoutBuilder(builder: (context, box) {
      final slot = (box.maxWidth / n).clamp(46.0, 120.0).toDouble();
      final contentW = slot * n;
      final scrolls = contentW > box.maxWidth;

      final chart = SizedBox(
        width: scrolls ? contentW : box.maxWidth,
        child: Column(children: [
          Container(
            height: _barArea + 28,
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _line, width: 1.5)),
            ),
            child: Row(
              children: [
                for (var i = 0; i < n; i++)
                  SizedBox(
                    width: scrolls ? slot : box.maxWidth / n,
                    child: _Bar(
                      value: values[i],
                      fraction: maxV <= 0 ? 0 : values[i] / maxV,
                      color: color,
                      isPeak: i == peakIndex,
                      maxHeight: _barArea,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            for (var i = 0; i < n; i++)
              SizedBox(
                width: scrolls ? slot : box.maxWidth / n,
                child: Text(labels[i],
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 10.5,
                        color: i == peakIndex ? _ink : _muted,
                        fontWeight: i == peakIndex ? FontWeight.w800 : FontWeight.w600)),
              ),
          ]),
        ]),
      );

      if (!scrolls) return chart;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        reverse: true, // starts at the most recent entries
        child: chart,
      );
    });
  }
}

class _Bar extends StatelessWidget {
  final double value;
  final double fraction;
  final Color color;
  final bool isPeak;
  final double maxHeight;
  const _Bar(
      {required this.value,
        required this.fraction,
        required this.color,
        required this.isPeak,
        required this.maxHeight});

  @override
  Widget build(BuildContext context) {
    final target = value <= 0 ? 4.0 : (fraction * maxHeight).clamp(8.0, maxHeight).toDouble();
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        SizedBox(
          height: 16,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_compact(value),
                style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: value <= 0 ? _muted : (isPeak ? color : _ink))),
          ),
        ),
        const SizedBox(height: 4),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: target),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          builder: (_, h, __) => Container(
            width: 22,
            height: h,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(7)),
              gradient: value <= 0
                  ? null
                  : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  color.withOpacity(isPeak ? 1 : .8),
                  color.withOpacity(isPeak ? .75 : .45),
                ],
              ),
              color: value <= 0 ? const Color(0xFFE2E8F0) : null,
            ),
          ),
        ),
      ],
    );
  }
}

// ───────────────────────────── fallback rows ────────────────────────────────

class _RowsCard extends StatelessWidget {
  final String title;
  final List<Map<String, dynamic>> rows;
  const _RowsCard({required this.title, required this.rows});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDeco(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _ink)),
        const SizedBox(height: 8),
        ...rows.take(30).map((r) {
          final fields =
          r.entries.where((e) => !_hidden(e.key) && _isScalar(e.value)).toList();
          return Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(12)),
            child: Column(
              children: fields
                  .map((e) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  Expanded(
                      child: Text(_humanize(e.key),
                          style: const TextStyle(fontSize: 12.5, color: _muted))),
                  Text(
                      e.value is num
                          ? _compactWithUnit(e.key, e.value as num)
                          : e.value.toString(),
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700, color: _ink)),
                ]),
              ))
                  .toList(),
            ),
          );
        }),
      ]),
    );
  }
}