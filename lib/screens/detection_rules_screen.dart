import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:school_app/controllers/transport_detection_controller.dart';
import 'transport_ui.dart';

/// Detection Rules & Thresholds — APIs 267 (load), 268 (save), 269 (reset).
/// School comes from the login token (no schoolId param).
class DetectionRulesScreen extends StatefulWidget {
  const DetectionRulesScreen({super.key});

  @override
  State<DetectionRulesScreen> createState() => _DetectionRulesScreenState();
}

class _Field {
  final String key, label, unit;
  final num min;
  final num? max;
  const _Field(this.key, this.label, this.unit, this.min, [this.max]);
}

class _Group {
  final String title, subtitle;
  final IconData icon;
  final Color color;
  final List<_Field> fields;
  const _Group(this.title, this.subtitle, this.icon, this.color, this.fields);
}

// Keys / min / max from the backend schema (PDF p.256).
const _groups = <_Group>[
  _Group('Tracking', 'How often the phone sends GPS pings', Icons.gps_fixed_rounded, TUi.blue, [
    _Field('pingIntervalMovingSec', 'Ping interval while moving', 'sec', 5),
    _Field('pingIntervalStationarySec', 'Ping interval when stationary', 'sec', 15),
  ]),
  _Group('Halts & stops', 'When a stop counts as a halt', Icons.pause_circle_rounded, TUi.violet, [
    _Field('haltRadiusM', 'Halt radius', 'm', 10),
    _Field('haltMinDurationMin', 'Halt minimum duration', 'min', 1),
    _Field('routeStopGeofenceRadiusM', 'Route-stop geofence radius', 'm', 10),
    _Field('routeCorridorWidthM', 'Route corridor width', 'm', 20),
  ]),
  _Group('Break handling', 'Nudges and auto-close for forgotten trips', Icons.free_breakfast_rounded, TUi.amber, [
    _Field('breakNudgeFirstMin', 'Break nudge (default until learned)', 'min', 1),
    _Field('breakNudgeSecondMin', 'Second nudge', 'min', 1),
    _Field('breakFlagMin', 'Break flag to Principal', 'min', 1),
    _Field('autoCloseDepotMin', 'Auto-close at depot after', 'min', 1),
  ]),
  _Group('Flag limits', 'When a trip or bus gets flagged', Icons.flag_rounded, TUi.rose, [
    _Field('adherenceFlagPct', 'Adherence flag below', '%', 0, 100),
    _Field('fuelEfficiencyDeviationPct', 'Fuel efficiency deviation flag', '%', 0, 100),
    _Field('odometerGpsGapPct', 'Odometer vs GPS gap flag', '%', 0, 100),
  ]),
  _Group('Trip limits', 'Auto-pause, escalation and learning', Icons.timer_rounded, TUi.teal, [
    _Field('maxTripHours', 'Max trip length before auto-pause', 'hours', 1),
    _Field('escalateUnansweredHours', 'Escalate unanswered question after', 'hours', 1),
    _Field('learningPeriodSchoolDays', 'Learning period per route', 'school days', 1),
  ]),
];

const _weightFields = <_Field>[
  _Field('trackerVsPhoneMismatch', 'Bus tracker vs phone mismatch', 'pts', 0, 100),
  _Field('corridorAdherenceAndStops', 'Route corridor adherence + stops hit', 'pts', 0, 100),
  _Field('motionSignature', 'Speed / acceleration signature', 'pts', 0, 100),
  _Field('deviceSignals', 'Device: registered, mock-location, vibration', 'pts', 0, 100),
  _Field('rosterSignals', 'Roster: leave, start place, duty window', 'pts', 0, 100),
];

const _weightColors = [TUi.blue, TUi.violet, TUi.teal, TUi.amber, TUi.rose];

class _DetectionRulesScreenState extends State<DetectionRulesScreen> {
  late final TransportDetectionController c;
  final _ctrls = <String, TextEditingController>{};
  Map<String, dynamic> _origT = {}, _origW = {};
  final _formKey = GlobalKey<FormState>();

  List<_Field> get _thresholdFields => [for (final g in _groups) ...g.fields];

  @override
  void initState() {
    super.initState();
    c = Get.isRegistered<TransportDetectionController>()
        ? Get.find<TransportDetectionController>()
        : Get.put(TransportDetectionController());
    for (final f in [..._thresholdFields, ..._weightFields]) {
      _ctrls[f.key] = TextEditingController();
    }
    _load();
  }

  @override
  void dispose() {
    for (final t in _ctrls.values) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    await c.getConfig();
    _origT = c.thresholds;
    _origW = c.misuseWeights;
    for (final f in _thresholdFields) {
      _ctrls[f.key]!.text = '${_origT[f.key] ?? ''}';
    }
    for (final f in _weightFields) {
      _ctrls[f.key]!.text = '${_origW[f.key] ?? ''}';
    }
    if (mounted) setState(() {});
  }

  num _w(String key) => num.tryParse(_ctrls[key]!.text.trim()) ?? 0;
  num _weightTotal() => _weightFields.fold<num>(0, (a, f) => a + _w(f.key));

  String? _validate(_Field f, String? v) {
    final n = num.tryParse((v ?? '').trim());
    if (n == null) return 'Number';
    if (n < f.min) return 'Min ${f.min}';
    if (f.max != null && n > f.max!) return 'Max ${f.max}';
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_weightTotal() != 100) {
      Get.snackbar('Error', 'Misuse weights must total 100 (now ${_weightTotal()})',
          backgroundColor: TUi.rose, colorText: Colors.white);
      return;
    }
    final t = <String, num>{}, w = <String, num>{};
    for (final f in _thresholdFields) {
      final n = num.parse(_ctrls[f.key]!.text.trim());
      if (n != _origT[f.key]) t[f.key] = n;
    }
    for (final f in _weightFields) {
      final n = num.parse(_ctrls[f.key]!.text.trim());
      if (n != _origW[f.key]) w[f.key] = n;
    }
    if (t.isEmpty && w.isEmpty) {
      Get.snackbar('Nothing to save', 'No values were changed', backgroundColor: TUi.blue, colorText: Colors.white);
      return;
    }
    if (await c.updateConfig(thresholds: t, misuseWeights: w)) _load();
  }

  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Reset to defaults?', style: TextStyle(fontWeight: FontWeight.w700)),
        content: const Text('All thresholds and misuse weights go back to the default values.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: TUi.rose),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Reset')),
        ],
      ),
    );
    if (ok == true && await c.resetConfig()) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TUi.bg,
      appBar: TUi.appBar('Detection Rules', actions: [
        IconButton(tooltip: 'Reset to defaults', onPressed: _reset, icon: const Icon(Icons.restart_alt_rounded)),
      ]),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: TUi.line))),
          child: Obx(() => FilledButton.icon(
            style: TUi.primaryButton,
            onPressed: c.isLoading.value ? null : _save,
            icon: const Icon(Icons.save_rounded),
            label: const Text('Save thresholds'),
          )),
        ),
      ),
      body: Obx(() {
        if (c.isLoading.value && c.config.value == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TUi.card(
                child: TUi.sectionHeader(Icons.tune_rounded, 'Detection rules',
                    subtitle: 'Defaults apply until enough school days of data exist per route. After that, '
                        'stop dwell and speed profiles are learned per route.',
                    trailing: c.config.value?['version'] == null
                        ? null
                        : TUi.pill('v${c.config.value!['version']}', TUi.blue)),
              ),
              for (final g in _groups) ...[
                const SizedBox(height: 14),
                TUi.card(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    TUi.sectionHeader(g.icon, g.title, subtitle: g.subtitle, color: g.color),
                    const SizedBox(height: 8),
                    for (final f in g.fields) _row(f),
                  ]),
                ),
              ],
              const SizedBox(height: 14),
              _weightsCard(),
              const SizedBox(height: 24),
            ],
          ),
        );
      }),
    );
  }

  Widget _row(_Field f, {Color? color, VoidCallback? onChanged}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(f.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: TUi.ink)),
          Text(f.unit, style: const TextStyle(fontSize: 11, color: TUi.mute)),
        ]),
      ),
      const SizedBox(width: 10),
      SizedBox(
        width: 84,
        child: TextFormField(
          controller: _ctrls[f.key],
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: color ?? TUi.blue),
          decoration: TUi.input('').copyWith(
            labelText: null,
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            isDense: true,
          ),
          validator: (v) => _validate(f, v),
          onChanged: (_) => onChanged?.call(),
        ),
      ),
    ]),
  );

  Widget _weightsCard() {
    final total = _weightTotal();
    final good = total == 100;
    final col = good ? TUi.green : TUi.rose;
    return TUi.card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TUi.sectionHeader(Icons.balance_rounded, 'Misuse score weights',
            color: TUi.violet,
            subtitle: 'Score 0–100. ≥ 70 high (Correspondent) · 40–69 review (Admin) · < 40 accepted.'),
        const SizedBox(height: 8),
        for (var i = 0; i < _weightFields.length; i++) ...[
          _row(_weightFields[i], color: _weightColors[i], onChanged: () => setState(() {})),
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (_w(_weightFields[i].key) / 100).clamp(0, 1).toDouble(),
                minHeight: 7,
                color: _weightColors[i],
                backgroundColor: _weightColors[i].withOpacity(.12),
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: col.withOpacity(.1), borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            Icon(good ? Icons.check_circle_rounded : Icons.error_rounded, color: col, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(good ? 'Total: $total / 100' : 'Total: $total / 100 — must be exactly 100',
                  style: TextStyle(color: col, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ]),
    );
  }
}