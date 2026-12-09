// Live trip page. Resolves schoolId, academicYear and busId dynamically, then
// shows LiveTripControlScreen. No constructor params, so it can be a normal
// GetPage route.
//
// NO POP-UPS. Like Swiggy / Zomato / Paytm, the screen itself reacts:
//   • errors / info      -> animated inline banner at the top of the content
//   • trip already live  -> inline "Resume / End" card
//   • location tip       -> inline hint card with an "Open settings" button
//   • trip ended         -> "Trip completed" card with the odometer form,
//                           then an inline result card
//   • trip running       -> pulsing LIVE pill in the header + live card

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

import 'package:school_app/controllers/auth_controller.dart';
import 'package:school_app/controllers/school_controller.dart';
import 'package:school_app/controllers/transport_controller.dart';
import 'package:school_app/controllers/trip_tracking_controller.dart';
import 'package:school_app/screens/live_trip_control_screen.dart';

class LiveTripPage extends StatefulWidget {
  const LiveTripPage({super.key});

  @override
  State<LiveTripPage> createState() => _LiveTripPageState();
}

class _LiveTripPageState extends State<LiveTripPage> {
  static const Color _accentBlue = Color(0xFF2563EB);
  static const Color _borderColor = Color(0xFFE2E8F0);
  static const Color _surfaceBg = Color(0xFFF8FAFC);
  static const Color _ink = Color(0xFF0F172A);

  final AuthController _auth = Get.find<AuthController>();
  final TransportController _transport = Get.find<TransportController>();
  final TripTrackingController _tracker = TripTrackingController.to;
  final GetStorage _box = GetStorage();

  SchoolController? get _school =>
      Get.isRegistered<SchoolController>() ? Get.find<SchoolController>() : null;

  String? _busId;
  String? _busLabel;
  String? _ongoingTripId; // ongoing on the server but not tracked on this phone
  String? _odoTripId; // trip that just ended -> odometer form is shown
  Map<String, dynamic>? _odoResult; // saved odometer result card
  Timer? _resultTimer;
  final List<Worker> _workers = [];

  // Same rule as DailyTripLogDirectoryScreen.
  String? get _schoolId {
    final role = _auth.user.value?.role.toLowerCase() ?? '';
    if (role == 'correspondent') return _school?.selectedSchool.value?.id;
    return _auth.user.value?.schoolId;
  }

  // School's current academic year (School.currentAcademicYear).
  String? get _academicYear {
    final role = _auth.user.value?.role.toLowerCase() ?? '';
    String? y = _school?.selectedSchool.value?.currentAcademicYear;
    if ((y == null || y.isEmpty) && role != 'correspondent') {
      y = _auth.userSchool.value?['currentAcademicYear']?.toString();
    }
    return (y == null || y.trim().isEmpty) ? null : y.trim();
  }

  String get _storageKey => 'live_trip_bus_${_schoolId ?? ''}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());

    if (_school != null) {
      _workers.add(ever(_school!.selectedSchool, (_) {
        if (mounted) _load();
      }));
    }
    _workers.add(ever(_auth.user, (_) {
      if (mounted) _load();
    }));
    // After a trip ends, re-check the server.
    _workers.add(ever(_tracker.tripId, (_) {
      if (mounted) _checkOngoing();
    }));
    // The server said this bus already has a trip (409): show Resume / End.
    _workers.add(ever(_tracker.existingTripId, (id) {
      if (id != null && mounted) setState(() => _ongoingTripId = id);
    }));
    // Trip ended -> inline "Trip completed" card with the odometer form.
    _workers.add(ever(_tracker.endedTripId, (id) {
      if (id != null && mounted) {
        _tracker.endedTripId.value = null;
        _resultTimer?.cancel();
        setState(() {
          _odoTripId = id;
          _odoResult = null;
          _ongoingTripId = null;
        });
      }
    }));
  }

  @override
  void dispose() {
    _resultTimer?.cancel();
    for (final w in _workers) {
      w.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final s = _schoolId;
    if (s == null || s.isEmpty) return;
    await _transport.getBusDropdown(s);
    if (!mounted) return;

    // Keep the bus of a trip running on this phone; otherwise restore last pick.
    final wanted = _tracker.busId.value ?? _box.read<String>(_storageKey);
    final match = _transport.busDropdown
        .firstWhereOrNull((b) => b['_id']?.toString() == wanted);
    setState(() {
      _busId = match?['_id']?.toString();
      _busLabel = match == null ? null : _labelOf(match);
    });
    _checkOngoing();
  }

  // busNumber can be null and two buses can share a number, so show both.
  String _labelOf(Map b) {
    final number = b['busNumber']?.toString().trim() ?? '';
    final reg = b['registrationNo']?.toString().trim() ?? '';
    if (number.isNotEmpty && reg.isNotEmpty) return '$number · $reg';
    return number.isNotEmpty ? number : (reg.isNotEmpty ? reg : 'Bus');
  }

  Future<void> _checkOngoing() async {
    final s = _schoolId, b = _busId, y = _academicYear;
    if (s == null || b == null || y == null || _tracker.isTripActive) {
      if (mounted) setState(() => _ongoingTripId = null);
      return;
    }
    final id = await _tracker.findOngoingTripId(
        schoolId: s, busId: b, academicYear: y);
    if (mounted) setState(() => _ongoingTripId = id);
  }

  /// Saves the odometer from the inline card. Returns true on success.
  Future<bool> _saveOdometer(double opening, double closing) async {
    final tripId = _odoTripId;
    if (tripId == null) return false;
    final trip = await _tracker.submitOdometer(
        tripId: tripId, opening: opening, closing: closing);
    if (trip == null || !mounted) return false; // error shows as inline notice
    setState(() {
      _odoTripId = null;
      _odoResult = trip;
    });
    _resultTimer?.cancel();
    _resultTimer = Timer(const Duration(seconds: 9), () {
      if (mounted) setState(() => _odoResult = null);
    });
    return true;
  }

  // ─────────────────────────────────────────────────────────────────── build

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surfaceBg,
      appBar: AppBar(
        backgroundColor: _accentBlue,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text('Live Trip',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
      ),
      body: SafeArea(
        child: Obx(() {
          final schoolId = _schoolId;
          final year = _academicYear;
          final active = _tracker.isTripActive;
          final buses = _transport.busDropdown.toList();

          if (schoolId == null || schoolId.isEmpty) {
            return const Center(
                child: CircularProgressIndicator(color: _accentBlue));
          }
          if (year == null) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: _Notice(
                  'The academic year is not set for this school. Set it in '
                      'School settings, then come back.'),
            );
          }

          return Column(
            children: [
              _header(year, active),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  children: [
                    // Inline error / info banner (replaces snackbars)
                    _noticeBar(),
                    Appear(child: _pickerCard(buses, active)),
                    const SizedBox(height: 14),
                    // Trip already running for this bus -> Resume / End
                    AppearSwap(
                      child: (_ongoingTripId != null && !active)
                          ? _ongoingBanner()
                          : null,
                    ),
                    // Inline location tip (replaces the "Tip" popup)
                    AppearSwap(
                      child: (active && _tracker.permissionTip.value)
                          ? _tipCard()
                          : null,
                    ),
                    // Trip finished -> odometer form, then result
                    AppearSwap(
                      child: _odoTripId != null
                          ? _OdometerCard(
                        key: ValueKey('odo-$_odoTripId'),
                        onSave: _saveOdometer,
                        onSkip: () => setState(() => _odoTripId = null),
                      )
                          : (_odoResult != null
                          ? _OdometerResult(
                        key: const ValueKey('odo-result'),
                        trip: _odoResult!,
                      )
                          : null),
                    ),
                    if (_busId != null)
                      Appear(
                        order: 1,
                        child: LiveTripControlScreen(
                          key: ValueKey('$schoolId|$_busId|$year'),
                          schoolId: schoolId,
                          busId: _busId!,
                          academicYear: year,
                          busLabel: _busLabel,
                        ),
                      )
                    else
                      const _Notice('Select a bus to start a trip.'),
                  ],
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  /// Blue block: caption, bold bus name, sub-line, and a pulsing LIVE pill
  /// while a trip is running.
  Widget _header(String year, bool active) {
    return Container(
      width: double.infinity,
      color: _accentBlue,
      padding: const EdgeInsets.fromLTRB(20, 2, 16, 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Daily Grades · Driver',
                    style: TextStyle(
                        color: Colors.white.withOpacity(.8), fontSize: 12)),
                const SizedBox(height: 2),
                Text(_busLabel ?? 'Select a bus',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text('Academic year: $year',
                    style: TextStyle(
                        color: Colors.white.withOpacity(.8), fontSize: 12)),
              ],
            ),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            transitionBuilder: (w, a) => FadeTransition(
                opacity: a, child: ScaleTransition(scale: a, child: w)),
            child: active
                ? Container(
              key: const ValueKey('live-pill'),
              padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.18),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: const [
                  LivePulseDot(color: Color(0xFF4ADE80), size: 22),
                  SizedBox(width: 2),
                  Text('LIVE',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .6)),
                ],
              ),
            )
                : const SizedBox.shrink(key: ValueKey('no-pill')),
          ),
        ],
      ),
    );
  }

  /// Animated inline banner for errors / info from the tracker.
  Widget _noticeBar() {
    return Obx(() {
      final n = _tracker.notice.value;
      return AppearSwap(
        child: n == null
            ? null
            : _NoticeCard(
          key: ValueKey('notice-${n.id}'),
          notice: n,
          onClose: () => _tracker.notice.value = null,
        ),
      );
    });
  }

  Widget _pickerCard(List<Map<String, dynamic>> buses, bool active) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderColor),
        boxShadow: const [
          BoxShadow(
              color: Color(0x0D0F172A), blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      child: DropdownButtonFormField<String>(
        value: buses.any((b) => b['_id']?.toString() == _busId) ? _busId : null,
        isExpanded: true,
        style: const TextStyle(
            fontSize: 14, color: Colors.black87, fontWeight: FontWeight.w600),
        decoration: InputDecoration(
          labelText: 'Bus',
          labelStyle: const TextStyle(fontSize: 12.5),
          prefixIcon: const Icon(Icons.directions_bus_rounded,
              color: _accentBlue, size: 20),
          filled: true,
          fillColor: _surfaceBg,
          contentPadding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _borderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _accentBlue, width: 1.5),
          ),
          disabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _borderColor),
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
        // Locked while a trip runs on this phone.
        onChanged: active
            ? null
            : (v) {
          final b = buses.firstWhere((x) => x['_id']?.toString() == v);
          _box.write(_storageKey, v);
          setState(() {
            _busId = v;
            _busLabel = _labelOf(b);
            _odoResult = null;
          });
          _checkOngoing();
        },
      ),
    );
  }

  Widget _ongoingBanner() {
    final id = _ongoingTripId!;
    return Container(
      key: ValueKey('ongoing-$id'),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFED7AA)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.history_rounded,
                  size: 20, color: Color(0xFFB45309)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('A trip is already in progress for this bus',
                    style:
                    TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'It is not being tracked on this phone. Resume sharing '
                'the location, or end the trip.',
            style: TextStyle(fontSize: 12.5, color: Colors.black87),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => _tracker.endOngoingTrip(id),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.orange.shade800,
                ),
                child: const Text('End trip', style: TextStyle(fontSize: 12.5)),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  _tracker.resumeTrip(tripId: id, busId: _busId!);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accentBlue,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Resume', style: TextStyle(fontSize: 12.5)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Inline replacement for the old "Tip" popup.
  Widget _tipCard() {
    return Container(
      key: const ValueKey('tip'),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Row(
        children: [
          const Icon(Icons.my_location_rounded, color: _accentBlue, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Keep tracking steady',
                    style:
                    TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                const SizedBox(height: 2),
                const Text(
                  'Set Location to "Allow all the time" so sharing continues '
                      'when the screen is locked.',
                  style: TextStyle(fontSize: 12.5, color: Colors.black87),
                ),
                const SizedBox(height: 2),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: _tracker.openSettings,
                    style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 30),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        foregroundColor: _accentBlue),
                    child: const Text('Open settings',
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Dismiss',
            icon: const Icon(Icons.close_rounded, size: 18),
            color: Colors.black45,
            onPressed: () => _tracker.permissionTip.value = false,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

/// Inline error / info banner.
class _NoticeCard extends StatelessWidget {
  final TripNotice notice;
  final VoidCallback onClose;
  const _NoticeCard({super.key, required this.notice, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final isError = notice.kind == NoticeKind.error;
    final bg = isError ? const Color(0xFFFFF1F2) : const Color(0xFFEFF6FF);
    final border = isError ? const Color(0xFFFECDD3) : const Color(0xFFBFDBFE);
    final fg = isError ? const Color(0xFFE11D48) : const Color(0xFF2563EB);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Icon(isError ? Icons.error_outline_rounded : Icons.info_outline_rounded,
              color: fg, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(notice.text,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A))),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 18),
            color: Colors.black45,
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  final String text;
  const _Notice(this.text);

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(vertical: 8),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _LiveTripPageState._borderColor),
    ),
    child: Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.black54, fontSize: 13),
      ),
    ),
  );
}

/// "Trip completed" card with the opening / closing odometer form (224C).
/// "Skip" just closes it. Replaces the old dialog.
class _OdometerCard extends StatefulWidget {
  final Future<bool> Function(double opening, double closing) onSave;
  final VoidCallback onSkip;
  const _OdometerCard({super.key, required this.onSave, required this.onSkip});

  @override
  State<_OdometerCard> createState() => _OdometerCardState();
}

class _OdometerCardState extends State<_OdometerCard> {
  final _form = GlobalKey<FormState>();
  final _opening = TextEditingController();
  final _closing = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _opening.dispose();
    _closing.dispose();
    super.dispose();
  }

  String? _num(String? v) =>
      double.tryParse((v ?? '').trim()) == null ? 'Enter a number' : null;

  InputDecoration _dec(String label) => InputDecoration(
    labelText: label,
    labelStyle: const TextStyle(fontSize: 12.5),
    filled: true,
    fillColor: _LiveTripPageState._surfaceBg,
    isDense: true,
    contentPadding:
    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _LiveTripPageState._borderColor),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide:
      const BorderSide(color: _LiveTripPageState._accentBlue, width: 1.5),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFFE11D48)),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFFE11D48), width: 1.5),
    ),
  );

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    HapticFeedback.selectionClick();
    setState(() => _saving = true);
    final ok = await widget.onSave(
        double.parse(_opening.text.trim()), double.parse(_closing.text.trim()));
    if (!ok && mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _LiveTripPageState._borderColor),
        boxShadow: const [
          BoxShadow(
              color: Color(0x120F172A), blurRadius: 16, offset: Offset(0, 6)),
        ],
      ),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 650),
                  curve: Curves.elasticOut,
                  builder: (_, v, c) => Transform.scale(scale: v, child: c),
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(
                        color: Color(0xFFD1FAE5), shape: BoxShape.circle),
                    child: const Icon(Icons.check_rounded,
                        color: Color(0xFF059669), size: 26),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Trip completed',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800)),
                      Text('Add odometer readings (optional)',
                          style: TextStyle(
                              fontSize: 12.5, color: Color(0xFF64748B))),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _opening,
                    style: const TextStyle(fontSize: 14),
                    keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                    decoration: _dec('Opening (km)'),
                    validator: _num,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _closing,
                    style: const TextStyle(fontSize: 14),
                    keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                    decoration: _dec('Closing (km)'),
                    validator: (v) {
                      final e = _num(v);
                      if (e != null) return e;
                      final o = double.tryParse(_opening.text.trim());
                      if (o != null && double.parse(v!.trim()) < o) {
                        return 'Below opening';
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                TextButton(
                  onPressed: _saving ? null : widget.onSkip,
                  style:
                  TextButton.styleFrom(foregroundColor: Colors.black54),
                  child: const Text('Skip', style: TextStyle(fontSize: 13)),
                ),
                const Spacer(),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _LiveTripPageState._accentBlue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 22, vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _saving
                      ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2.5))
                      : const Text('Save',
                      style: TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Result after saving the odometer (replaces the old snackbar).
class _OdometerResult extends StatelessWidget {
  final Map<String, dynamic> trip;
  const _OdometerResult({super.key, required this.trip});

  @override
  Widget build(BuildContext context) {
    final flagged = trip['kmDiscrepancyFlag'] == true;
    final bg = flagged ? const Color(0xFFFFFBEB) : const Color(0xFFECFDF5);
    final border = flagged ? const Color(0xFFFDE68A) : const Color(0xFFA7F3D0);
    final fg = flagged ? const Color(0xFFB45309) : const Color(0xFF059669);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 600),
            curve: Curves.elasticOut,
            builder: (_, v, c) => Transform.scale(scale: v, child: c),
            child: Icon(
                flagged
                    ? Icons.warning_amber_rounded
                    : Icons.check_circle_rounded,
                color: fg,
                size: 28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(flagged ? 'Please check the odometer' : 'Odometer saved',
                    style: const TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  'Odometer ${trip['kmRun'] ?? '-'} km · GPS ${trip['trackedKm'] ?? '-'} km'
                      '${flagged ? '. The two differ by more than expected.' : ''}',
                  style: const TextStyle(
                      fontSize: 12.5, color: Color(0xFF334155)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}