// lib/screens/bus_assignment_page.dart
//
// Assign a bus to a STUDENT and to a DRIVER (login user).
//   Student: PATCH /api/student/v1/:studentId/assign-bus   {busId}
//            roles: correspondent, administrator, accountant
//   Driver : PUT   /api/user/driver/update-bus/:userId     {busId}
//            roles: correspondent, principal, administrator
//
// Needs TransportBinding on the route (for TransportController.getBusDropdown).

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart' hide Response, FormData, MultipartFile;

import 'package:school_app/controllers/auth_controller.dart';
import 'package:school_app/controllers/school_controller.dart';
import 'package:school_app/controllers/transport_controller.dart';
import 'package:school_app/services/api_service.dart';

// Move these into ApiConstants if you prefer.
class _Api {
  static const students = '/api/student/getall';
  static String driverUsers(String schoolId) => '/api/user/driver/$schoolId';
  static String assignStudentBus(String studentId) =>
      '/api/student/v1/$studentId/assign-bus';
  static String assignDriverBus(String userId) =>
      '/api/user/driver/update-bus/$userId';
}

class BusAssignmentPage extends StatefulWidget {
  const BusAssignmentPage({super.key});

  @override
  State<BusAssignmentPage> createState() => _BusAssignmentPageState();
}

class _BusAssignmentPageState extends State<BusAssignmentPage>
    with SingleTickerProviderStateMixin {
  static const Color _accentBlue = Color(0xFF2563EB);
  static const Color _softBlue = Color(0xFFDBEAFE);
  static const Color _borderColor = Color(0xFFE2E8F0);
  static const Color _surfaceBg = Color(0xFFF8FAFC);

  final _api = Get.find<ApiService>();
  final _auth = Get.find<AuthController>();
  final _transport = Get.find<TransportController>();
  late final TabController _tabs;
  final _search = TextEditingController();
  final List<Worker> _workers = [];
  Timer? _debounce;

  List _students = [];
  List _drivers = [];
  bool _loadingStudents = false;
  bool _loadingDrivers = false;
  String? _savingId;

  SchoolController? get _school =>
      Get.isRegistered<SchoolController>() ? Get.find<SchoolController>() : null;

  String? get _schoolId {
    final role = _auth.user.value?.role.toLowerCase() ?? '';
    if (role == 'correspondent') return _school?.selectedSchool.value?.id;
    return _auth.user.value?.schoolId;
  }

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAll());
    if (_school != null) {
      _workers.add(ever(_school!.selectedSchool, (_) {
        if (mounted) _loadAll();
      }));
    }
  }

  @override
  void dispose() {
    for (final w in _workers) {
      w.dispose();
    }
    _debounce?.cancel();
    _search.dispose();
    _tabs.dispose();
    super.dispose();
  }

  // ── Loading ───────────────────────────────────────────────────────────────
  Future<void> _loadAll() async {
    final s = _schoolId;
    if (s == null || s.isEmpty) return;
    await _transport.getBusDropdown(s);
    if (mounted) setState(() {});
    await Future.wait([_loadStudents(), _loadDrivers()]);
  }

  List _asList(dynamic data) {
    dynamic list = data;
    if (list is Map) {
      list = list['students'] ?? list['users'] ?? list['data'] ?? [];
    }
    if (list is! List) return [];
    return list
        .whereType()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> _loadStudents() async {
    final s = _schoolId;
    if (s == null) return;
    setState(() => _loadingStudents = true);
    try {
      final res = await _api.get(_Api.students, queryParameters: {
        'schoolId': s,
        'page': 1,
        'limit': 50,
        if (_search.text.trim().isNotEmpty) 'search': _search.text.trim(),
      });
      if (res.data['ok'] == true) _students = _asList(res.data['data']);
    } catch (e) {
      _toast('Could not load students: ${_err(e)}', error: true);
    } finally {
      if (mounted) setState(() => _loadingStudents = false);
    }
  }

  Future<void> _loadDrivers() async {
    final s = _schoolId;
    if (s == null) return;
    setState(() => _loadingDrivers = true);
    try {
      final res = await _api.get(_Api.driverUsers(s));
      if (res.data['ok'] == true) _drivers = _asList(res.data['data']);
    } catch (e) {
      _toast('Could not load drivers: ${_err(e)}', error: true);
    } finally {
      if (mounted) setState(() => _loadingDrivers = false);
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────
  String _err(Object e) {
    if (e is DioException) {
      final d = e.response?.data;
      if (d is Map && d['message'] != null) return d['message'].toString();
      return e.message ?? 'Request failed';
    }
    return e.toString();
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontSize: 13)),
      backgroundColor: error ? Colors.red.shade700 : Colors.green.shade700,
    ));
  }

  String _busLabel(Map b) {
    final number = b['busNumber']?.toString().trim() ?? '';
    final reg = b['registrationNo']?.toString().trim() ?? '';
    if (number.isNotEmpty && reg.isNotEmpty) return '$number · $reg';
    return number.isNotEmpty ? number : (reg.isNotEmpty ? reg : 'Bus');
  }

  /// busId on a student/user can be an id string or a populated object.
  String? _busIdOf(Map<String, dynamic> item) {
    final b = item['busId'];
    if (b is Map) return b['_id']?.toString();
    return b?.toString();
  }

  String _busLabelFor(Map<String, dynamic> item) {
    final b = item['busId'];
    if (b is Map) return _busLabel(b);
    final id = b?.toString();
    if (id == null || id.isEmpty) return 'No bus assigned';
    final match = _transport.busDropdown
        .firstWhereOrNull((x) => x['_id']?.toString() == id);
    return match == null ? 'Bus assigned' : _busLabel(match);
  }

  String _studentName(Map<String, dynamic> s) {
    final direct = s['name'] ?? s['studentName'] ?? s['fullName'];
    if (direct != null && direct.toString().trim().isNotEmpty) {
      return direct.toString();
    }
    final first = s['firstName']?.toString() ?? '';
    final last = s['lastName']?.toString() ?? '';
    final joined = '$first $last'.trim();
    return joined.isEmpty ? 'Student' : joined;
  }

  String _studentSubtitle(Map<String, dynamic> s) {
    String pick(dynamic v) =>
        v is Map ? (v['name']?.toString() ?? '') : (v?.toString() ?? '');
    final cls = pick(s['classId'] ?? s['class']);
    final sec = pick(s['sectionId'] ?? s['section']);
    final classPart = [cls, sec].where((e) => e.isNotEmpty).join(' - ');
    return classPart.isEmpty ? '' : '$classPart  •  ';
  }

  String _initial(String text) {
    final t = text.trim();
    return t.isEmpty ? '?' : t[0].toUpperCase();
  }

  // ── Bus picker ────────────────────────────────────────────────────────────
  Future<String?> _pickBus({String? currentId}) {
    final buses = _transport.busDropdown.toList();
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Select bus',
                    style:
                    TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              ),
              const Divider(height: 1, color: _borderColor),
              if (buses.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No buses found for this school',
                        style: TextStyle(fontSize: 13)))
              else
                ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(ctx).size.height * 0.55),
                  child: ListView(
                    shrinkWrap: true,
                    children: buses.map((b) {
                      final id = b['_id']?.toString();
                      final selected = id == currentId;
                      return ListTile(
                        leading: CircleAvatar(
                          radius: 17,
                          backgroundColor: selected ? _softBlue : _surfaceBg,
                          child: Icon(
                            Icons.directions_bus_rounded,
                            size: 17,
                            color: selected ? _accentBlue : Colors.grey.shade600,
                          ),
                        ),
                        title: Text(
                          _busLabel(b),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected ? _accentBlue : Colors.black87,
                          ),
                        ),
                        trailing: selected
                            ? const Icon(Icons.check_circle,
                            color: _accentBlue, size: 20)
                            : null,
                        onTap: () => Navigator.pop(ctx, id),
                      );
                    }).toList(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Assign ────────────────────────────────────────────────────────────────
  Future<void> _assignStudent(Map<String, dynamic> student) async {
    final id = student['_id']?.toString();
    if (id == null) return;
    final busId = await _pickBus(currentId: _busIdOf(student));
    if (busId == null) return;
    setState(() => _savingId = id);
    try {
      await _api.dio.patch(_Api.assignStudentBus(id), data: {'busId': busId});
      _toast('Bus assigned to ${_studentName(student)}');
      await _loadStudents();
    } catch (e) {
      _toast(_err(e), error: true);
    } finally {
      if (mounted) setState(() => _savingId = null);
    }
  }

  Future<void> _assignDriver(Map<String, dynamic> driver) async {
    final id = driver['_id']?.toString();
    if (id == null) return;
    final busId = await _pickBus(currentId: _busIdOf(driver));
    if (busId == null) return;
    setState(() => _savingId = id);
    try {
      await _api.put(_Api.assignDriverBus(id), data: {'busId': busId});
      _toast('Bus assigned to ${driver['userName'] ?? 'driver'}');
      await _loadDrivers();
    } catch (e) {
      _toast(_err(e), error: true);
    } finally {
      if (mounted) setState(() => _savingId = null);
    }
  }

  // ── UI ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surfaceBg,
      appBar: AppBar(
        backgroundColor: _accentBlue,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text('Bus Assignment',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          labelStyle:
          const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          unselectedLabelStyle:
          const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
          tabs: const [Tab(text: 'Students'), Tab(text: 'Drivers')],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [_studentsTab(), _driversTab()],
      ),
    );
  }

  Widget _studentsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _search,
            style: const TextStyle(fontSize: 13.5),
            decoration: InputDecoration(
              hintText: 'Search students',
              hintStyle: const TextStyle(fontSize: 13),
              prefixIcon:
              const Icon(Icons.search, color: _accentBlue, size: 20),
              filled: true,
              fillColor: Colors.white,
              contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _borderColor),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _accentBlue, width: 1.5),
              ),
              isDense: true,
            ),
            onChanged: (_) {
              _debounce?.cancel();
              _debounce =
                  Timer(const Duration(milliseconds: 400), _loadStudents);
            },
          ),
        ),
        Expanded(
          child: _loadingStudents
              ? const Center(
              child: CircularProgressIndicator(color: _accentBlue))
              : RefreshIndicator(
            color: _accentBlue,
            onRefresh: _loadStudents,
            child: _students.isEmpty
                ? ListView(children: const [
              Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                      child: Text('No students found',
                          style: TextStyle(fontSize: 13))))
            ])
                : ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: _students.length,
              separatorBuilder: (_, __) =>
              const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final s = _students[i];
                final name = _studentName(s);
                return _tile(
                  id: s['_id']?.toString(),
                  leadingText: _initial(name),
                  title: name,
                  subtitle:
                  '${_studentSubtitle(s)}${_busLabelFor(s)}',
                  hasBus: _busIdOf(s) != null,
                  onTap: () => _assignStudent(s),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _driversTab() {
    if (_loadingDrivers) {
      return const Center(child: CircularProgressIndicator(color: _accentBlue));
    }
    return RefreshIndicator(
      color: _accentBlue,
      onRefresh: _loadDrivers,
      child: _drivers.isEmpty
          ? ListView(children: const [
        Padding(
            padding: EdgeInsets.all(32),
            child: Center(
                child: Text('No driver users found',
                    style: TextStyle(fontSize: 13))))
      ])
          : ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: _drivers.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final d = _drivers[i];
          return _tile(
            id: d['_id']?.toString(),
            leadingIcon: Icons.directions_bus_rounded,
            title: d['userName']?.toString() ?? 'Driver',
            subtitle: _busLabelFor(d),
            hasBus: _busIdOf(d) != null,
            onTap: () => _assignDriver(d),
          );
        },
      ),
    );
  }

  Widget _tile({
    required String? id,
    required String title,
    required String subtitle,
    required bool hasBus,
    required VoidCallback onTap,
    String? leadingText,
    IconData? leadingIcon,
  }) {
    final saving = _savingId != null && _savingId == id;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F172A),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        leading: CircleAvatar(
          radius: 19,
          backgroundColor: _softBlue,
          child: leadingIcon != null
              ? Icon(leadingIcon, color: _accentBlue, size: 19)
              : Text(
            leadingText ?? '?',
            style: const TextStyle(
              color: _accentBlue,
              fontWeight: FontWeight.w700,
              fontSize: 13.5,
            ),
          ),
        ),
        title: Text(title,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              color: hasBus ? Colors.black54 : Colors.orange.shade700,
              fontWeight: hasBus ? FontWeight.w400 : FontWeight.w500,
            ),
          ),
        ),
        trailing: saving
            ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
                strokeWidth: 2, color: _accentBlue))
            : TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            foregroundColor: _accentBlue,
            backgroundColor: hasBus ? _surfaceBg : _softBlue,
            padding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8)),
          ),
          child: Text(
            hasBus ? 'Change' : 'Assign',
            style: const TextStyle(
                fontWeight: FontWeight.w600, fontSize: 12.5),
          ),
        ),
      ),
    );
  }
}
