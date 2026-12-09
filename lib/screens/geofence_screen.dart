import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:school_app/controllers/geofence_controller.dart';
import 'package:school_app/controllers/school_controller.dart';
import 'transport_ui.dart'; // adjust path if you place it elsewhere

/// Label shown to the user → value sent to the API.
/// CONFIRMED from your data: the backend stores "School" (capitalised).
/// The other four follow the same pattern but are NOT confirmed. If create
/// fails for one, the snackbar shows the backend's allowed values; fix here.
const Map<String, String> kGeofenceTypes = {
  'School': 'School',
  'Depot': 'Depot',
  'Workshop': 'Workshop',
  'Fuel pump': 'Fuel pump',
  'Approved halt (meal)': 'Approved halt (meal)',
};

/// Groups any backend spelling (School / school / fuel_pump / Fuel pump …).
String geofenceKind(String? type) {
  final t = (type ?? '').toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  if (t.contains('school')) return 'school';
  if (t.contains('depot')) return 'depot';
  if (t.contains('workshop')) return 'workshop';
  if (t.contains('fuel')) return 'fuel';
  if (t.contains('halt') || t.contains('meal')) return 'halt';
  if (t.contains('route')) return 'route';
  return 'other';
}

IconData _kindIcon(String k) => switch (k) {
  'school' => Icons.school_rounded,
  'depot' => Icons.warehouse_rounded,
  'workshop' => Icons.build_circle_rounded,
  'fuel' => Icons.local_gas_station_rounded,
  'halt' => Icons.restaurant_rounded,
  'route' => Icons.pin_drop_rounded,
  _ => Icons.place_rounded,
};

Color _kindColor(String k) => switch (k) {
  'school' => TUi.blue,
  'depot' => TUi.violet,
  'workshop' => TUi.amber,
  'fuel' => TUi.teal,
  'halt' => TUi.rose,
  'route' => TUi.green,
  _ => TUi.mute,
};

class GeofencesScreen extends StatefulWidget {
  const GeofencesScreen({super.key});

  @override
  State<GeofencesScreen> createState() => _GeofencesScreenState();
}

class _GeofencesScreenState extends State<GeofencesScreen> {
  late final GeofenceController c;
  late final SchoolController sc;
  Worker? _schoolWorker;
  String? get _sid => sc.selectedSchool.value?.id;
  String? _kindFilter; // geofenceKind
  bool _inactiveOnly = false;

  @override
  void initState() {
    super.initState();
    c = Get.isRegistered<GeofenceController>() ? Get.find<GeofenceController>() : Get.put(GeofenceController());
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
    if (id == null) {
      c.geofences.clear();
      return;
    }
    // Filter on the client so any backend spelling of `type` still matches.
    await c.getGeofences(id, isActive: _inactiveOnly ? false : null);
  }

  Future<void> _openForm([Map<String, dynamic>? existing]) async {
    final id = _sid;
    if (id == null) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => _GeofenceForm(schoolId: id, existing: existing, c: c),
    );
    if (saved == true) _load();
  }

  Future<void> _delete(Map<String, dynamic> g) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Delete place?', style: TextStyle(fontWeight: FontWeight.w700)),
        content: Text('"${g['name']}" will stop auto-tagging trips.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: TUi.rose),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true && await c.deleteGeofence(g['_id'].toString())) _load();
  }

  Future<void> _toggleActive(Map<String, dynamic> g, bool v) async {
    final sid = _sid;
    if (sid == null) return;
    if (await c.updateGeofence(schoolId: sid, id: g['_id'].toString(), isActive: v)) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TUi.bg,
      appBar: TUi.appBar('Geofences', actions: [
        IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
      ]),
      floatingActionButton: Obx(() => FloatingActionButton.extended(
        backgroundColor: sc.selectedSchool.value == null ? TUi.mute : TUi.blue,
        foregroundColor: Colors.white,
        elevation: 3,
        onPressed: sc.selectedSchool.value == null ? null : () => _openForm(),
        icon: const Icon(Icons.add_location_alt_rounded, size: 20),
        label: const Text('Add place', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
      )),
      body: Obx(() {
        if (sc.selectedSchool.value == null) {
          return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Select a school first to manage its geofences.', textAlign: TextAlign.center),
              ));
        }
        final all = c.geofences.toList();
        final list = all.where((g) => _kindFilter == null || geofenceKind(g['type']?.toString()) == _kindFilter).toList();
        final active = all.where((g) => g['isActive'] != false).length;

        return RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
            children: [
              TUi.card(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  TUi.sectionHeader(Icons.share_location_rounded, 'Known places',
                      subtitle: 'Trip segments inside these places are auto-tagged. Anything outside a route '
                          'corridor or known place becomes "unclassified, needs review".'),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(child: TUi.statTile('Total places', '${all.length}')),
                    const SizedBox(width: 10),
                    Expanded(child: TUi.statTile('Active', '$active', color: TUi.green)),
                  ]),
                ]),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 44,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  TUi.chip('All', _kindFilter == null && !_inactiveOnly, () {
                    setState(() { _kindFilter = null; _inactiveOnly = false; });
                    _load();
                  }),
                  for (final label in kGeofenceTypes.keys)
                    TUi.chip(label, _kindFilter == geofenceKind(label), () {
                      final k = geofenceKind(label);
                      setState(() => _kindFilter = _kindFilter == k ? null : k);
                    }),
                  TUi.chip('Inactive only', _inactiveOnly, () {
                    setState(() => _inactiveOnly = !_inactiveOnly);
                    _load();
                  }),
                ]),
              ),
              const SizedBox(height: 6),
              if (c.isLoading.value && all.isEmpty)
                const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator()))
              else if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 50),
                  child: Column(children: [
                    TUi.iconBadge(Icons.location_off_rounded, color: TUi.mute, size: 52),
                    const SizedBox(height: 12),
                    const Text('No places yet', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    const Text('Tap "Add place" to create one.', style: TextStyle(color: TUi.mute)),
                  ]),
                )
              else
                for (final g in list) Padding(padding: const EdgeInsets.only(top: 12), child: _tile(g)),
            ],
          ),
        );
      }),
    );
  }

  Widget _tile(Map<String, dynamic> g) {
    final kind = geofenceKind(g['type']?.toString());
    final color = _kindColor(kind);
    final auto = g['isAutoGenerated'] == true;
    final active = g['isActive'] != false;
    final hours = g['activeHours'];
    final hasHours = hours is Map && (hours['start'] != null || hours['end'] != null);

    return Opacity(
      opacity: active ? 1 : .6,
      child: TUi.card(
        padding: const EdgeInsets.fromLTRB(14, 14, 8, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            TUi.iconBadge(_kindIcon(kind), color: color, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(g['name']?.toString() ?? '-',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: TUi.ink)),
                Text(g['type']?.toString() ?? '-', style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
              ]),
            ),
            if (!auto) Transform.scale(scale: .85, child: Switch(value: active, activeColor: TUi.blue, onChanged: (v) => _toggleActive(g, v))),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 6, children: [
            TUi.pill('${g['radiusM'] ?? '-'} m radius', TUi.blue, icon: Icons.radar_rounded),
            if (g['tag'] != null) TUi.pill(g['tag'].toString(), TUi.violet, icon: Icons.sell_rounded),
            if (auto) TUi.pill('Auto · route stop', TUi.mute, icon: Icons.auto_awesome_rounded),
            if (hasHours)
              TUi.pill('${hours['start'] ?? '--'} – ${hours['end'] ?? '--'}', TUi.amber, icon: Icons.schedule_rounded),
            if (!active) TUi.pill('Inactive', TUi.rose),
          ]),
          if (!auto)
            Align(
              alignment: Alignment.centerRight,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                TextButton.icon(
                    onPressed: () => _openForm(g),
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: const Text('Edit')),
                TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: TUi.rose),
                    onPressed: () => _delete(g),
                    icon: const Icon(Icons.delete_rounded, size: 18),
                    label: const Text('Delete')),
              ]),
            )
          else
            const SizedBox(height: 6),
        ]),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// Add / Edit form (bottom sheet)
// ═════════════════════════════════════════════════════════════════════════════
class _GeofenceForm extends StatefulWidget {
  final String schoolId;
  final Map<String, dynamic>? existing;
  final GeofenceController c;
  const _GeofenceForm({required this.schoolId, required this.existing, required this.c});

  @override
  State<_GeofenceForm> createState() => _GeofenceFormState();
}

class _GeofenceFormState extends State<_GeofenceForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _maps;
  late final TextEditingController _radius;
  String? _type;
  TimeOfDay? _start;
  TimeOfDay? _end;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final g = widget.existing;
    _name = TextEditingController(text: g?['name']?.toString() ?? '');
    _maps = TextEditingController(text: g?['mapsUrl']?.toString() ?? '');
    _radius = TextEditingController(text: g?['radiusM']?.toString() ?? '');
    _type = g?['type']?.toString();
    final h = g?['activeHours'];
    if (h is Map) {
      _start = _parse(h['start']);
      _end = _parse(h['end']);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _maps.dispose();
    _radius.dispose();
    super.dispose();
  }

  TimeOfDay? _parse(dynamic s) {
    if (s is! String || !s.contains(':')) return null;
    final p = s.split(':');
    final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
    return (h == null || m == null) ? null : TimeOfDay(hour: h, minute: m);
  }

  String _fmt(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pick(bool start) async {
    final t = await showTimePicker(
        context: context, initialTime: (start ? _start : _end) ?? const TimeOfDay(hour: 7, minute: 0));
    if (t != null) setState(() => start ? _start = t : _end = t);
  }

  /// Items for the type dropdown. Guarantees the current value matches
  /// exactly ONE item (this was the crash: backend sent "School", list had
  /// a different spelling).
  List<DropdownMenuItem<String>> _typeItems() {
    final items = [
      for (final e in kGeofenceTypes.entries) DropdownMenuItem(value: e.value, child: Text(e.key)),
    ];
    final cur = _type;
    if (cur != null && !items.any((i) => i.value == cur)) {
      final k = geofenceKind(cur);
      String? match;
      if (k != 'other') {
        for (final v in kGeofenceTypes.values) {
          if (geofenceKind(v) == k) match = v;
        }
      }
      if (match != null) {
        _type = match;
      } else {
        items.add(DropdownMenuItem(value: cur, child: Text(cur))); // unknown type: show as-is
      }
    }
    return items;
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    setState(() => _saving = true);
    final radius = _radius.text.trim().isEmpty ? null : num.parse(_radius.text.trim());
    final hours = (_start == null && _end == null)
        ? null
        : <String, String?>{
      'start': _start == null ? null : _fmt(_start!),
      'end': _end == null ? null : _fmt(_end!),
    };

    final ok = _isEdit
        ? await widget.c.updateGeofence(
        schoolId: widget.schoolId,
        id: widget.existing!['_id'].toString(),
        name: _name.text.trim(),
        mapsUrl: _maps.text.trim(),
        radiusM: radius,
        activeHours: hours)
        : await widget.c.createGeofence(
        schoolId: widget.schoolId,
        name: _name.text.trim(),
        type: _type!,
        mapsUrl: _maps.text.trim(),
        radiusM: radius,
        activeHours: hours);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _key,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(
                child: Container(
                    height: 4, width: 44, decoration: BoxDecoration(color: TUi.line, borderRadius: BorderRadius.circular(4)))),
            const SizedBox(height: 16),
            TUi.sectionHeader(_isEdit ? Icons.edit_location_alt_rounded : Icons.add_location_alt_rounded,
                _isEdit ? 'Edit place' : 'Add known place',
                subtitle: _isEdit ? 'Type cannot be changed after creation.' : 'Trips entering it will be auto-tagged.'),
            const SizedBox(height: 18),
            TextFormField(
              controller: _name,
              decoration: TUi.input('Name', icon: Icons.badge_rounded),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _type,
              isExpanded: true,
              decoration: TUi.input('Type', icon: Icons.category_rounded),
              items: _typeItems(),
              onChanged: _isEdit ? null : (v) => setState(() => _type = v),
              validator: (v) => v == null ? 'Select a type' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _maps,
              keyboardType: TextInputType.url,
              decoration: TUi.input('Google Maps link',
                  icon: Icons.link_rounded, helper: 'Open the place in Google Maps → Share → Copy link'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _radius,
              keyboardType: TextInputType.number,
              decoration: TUi.input('Radius (m)',
                  icon: Icons.radar_rounded, helper: 'Optional. Backend uses a default for the type. Allowed 5–2000'),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return null;
                final n = num.tryParse(v.trim());
                if (n == null || n < 5 || n > 2000) return 'Enter 5 to 2000';
                return null;
              },
            ),
            const SizedBox(height: 14),
            const Text('Active hours (optional)', style: TextStyle(fontWeight: FontWeight.w700, color: TUi.mute, fontSize: 12)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: _timeBtn('From', _start, () => _pick(true))),
              const SizedBox(width: 10),
              Expanded(child: _timeBtn('Until', _end, () => _pick(false))),
              if (_start != null || _end != null)
                IconButton(onPressed: () => setState(() { _start = null; _end = null; }), icon: const Icon(Icons.close_rounded)),
            ]),
            const SizedBox(height: 22),
            FilledButton(
              style: TUi.primaryButton,
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(_isEdit ? 'Save changes' : 'Save place'),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _timeBtn(String label, TimeOfDay? t, VoidCallback onTap) => OutlinedButton.icon(
    onPressed: onTap,
    icon: const Icon(Icons.schedule_rounded, size: 18),
    label: Text(t == null ? label : _fmt(t)),
    style: OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(44),
      foregroundColor: TUi.blue,
      side: const BorderSide(color: TUi.line),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}