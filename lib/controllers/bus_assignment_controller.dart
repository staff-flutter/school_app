import 'package:dio/dio.dart';
import 'package:get/get.dart' hide Response;
import 'package:school_app/constants/api_constants.dart';
import 'package:school_app/services/api_service.dart';

/// Bus Assignment module (APIs 255–260) + driver dropdown (8H).
/// Substitute driver for a bus for a date range. No snackbars: the screen
/// reads [error] and shows it inline.
class BusAssignmentController extends GetxController {
  final ApiService _api = Get.find();

  final isLoading = false.obs;
  final error = RxnString();
  final assignments = <Map<String, dynamic>>[].obs;
  final todayAssignments = <Map<String, dynamic>>[].obs;
  final kpis = Rxn<Map<String, dynamic>>();
  final driverOptions = <Map<String, dynamic>>[].obs;

  String _msg(Object e, String fb) {
    if (e is DioException) {
      final d = e.response?.data;
      if (d is Map && d['message'] != null) return d['message'].toString();
      if (e.message != null) return e.message!;
    }
    return fb;
  }

  List<Map<String, dynamic>> _list(dynamic d) =>
      List<Map<String, dynamic>>.from((d as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)));

  /// 8H — GET /api/user/drop-down/users/:schoolId/driver
  Future<void> loadDriverDropdown(String schoolId) async {
    try {
      final r = await _api.get('${ApiConstants.getUserDropdownByRole}/$schoolId/driver');
      if (r.data['ok'] == true) driverOptions.value = _list(r.data['data']);
    } catch (e) {
      error.value = _msg(e, 'Could not load drivers');
    }
  }

  /// 255 — body: busId, userId, reason, validFrom, validTo (ISO strings)
  Future<bool> createSubstitute({
    required String busId,
    required String userId,
    required String validFrom,
    required String validTo,
    String? reason,
  }) async {
    isLoading.value = true;
    error.value = null;
    try {
      final r = await _api.post(ApiConstants.busAssignmentSubstitute, data: {
        'busId': busId,
        'userId': userId,
        'validFrom': validFrom,
        'validTo': validTo,
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      });
      return r.data['ok'] == true;
    } catch (e) {
      error.value = _msg(e, 'Could not create substitute assignment');
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  /// 256 — query: busId, status (active | reverted | expired)
  Future<void> loadAssignments({String? busId, String? status}) async {
    isLoading.value = true;
    error.value = null;
    try {
      final r = await _api.get(ApiConstants.busAssignmentSubstitute, queryParameters: {
        if (busId != null) 'busId': busId,
        if (status != null) 'status': status,
      });
      if (r.data['ok'] == true) assignments.value = _list(r.data['data']);
    } catch (e) {
      error.value = _msg(e, 'Could not load assignments');
    } finally {
      isLoading.value = false;
    }
  }

  /// 257
  Future<Map<String, dynamic>?> getAssignment(String id) async {
    try {
      final r = await _api.get('${ApiConstants.busAssignmentSubstitute}/$id');
      if (r.data['ok'] == true) return Map<String, dynamic>.from(r.data['data']);
    } catch (e) {
      error.value = _msg(e, 'Could not load assignment');
    }
    return null;
  }

  /// 258 — body: userId, reason, validFrom, validTo, status
  Future<bool> updateAssignment(String id, Map<String, dynamic> body) async {
    isLoading.value = true;
    error.value = null;
    try {
      final r = await _api.put('${ApiConstants.busAssignmentSubstitute}/$id', data: body);
      return r.data['ok'] == true;
    } catch (e) {
      error.value = _msg(e, 'Could not update assignment');
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  /// 259
  Future<void> loadToday() async {
    try {
      final r = await _api.get(ApiConstants.busAssignmentToday);
      if (r.data['ok'] == true) todayAssignments.value = _list(r.data['data']);
    } catch (e) {
      error.value = _msg(e, 'Could not load today\'s assignments');
    }
  }

  /// 260
  Future<void> loadKpis() async {
    try {
      final r = await _api.get(ApiConstants.busAssignmentKpis);
      if (r.data['ok'] == true && r.data['data'] is Map) {
        kpis.value = Map<String, dynamic>.from(r.data['data']);
      }
    } catch (e) {
      error.value = _msg(e, 'Could not load assignment KPIs');
    }
  }
}