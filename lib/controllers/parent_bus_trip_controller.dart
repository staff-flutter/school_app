import 'dart:async';

import 'package:get/get.dart';
import 'package:school_app/constants/live_tracking_constants.dart';
import 'package:school_app/controllers/my_children_controller.dart';
import 'package:school_app/controllers/student_record_controller.dart';
import 'package:school_app/services/api_service.dart'; // VERIFY PATH
import 'package:school_app/services/tracking_socket_service.dart';

class ParentBusTripController extends GetxController {
  final _api = Get.find<ApiService>();
  final _socket = TrackingSocketService.to;

  MyChildrenController? get _childrenCtrl =>
      Get.isRegistered<MyChildrenController>() ? Get.find<MyChildrenController>() : null;

  StudentRecordController? get _studentRecordCtrl =>
      Get.isRegistered<StudentRecordController>() ? Get.find<StudentRecordController>() : null;

  final isLoading = false.obs;
  final errorMessage = RxnString();

  // Dynamic child & student details
  final children = [].obs;
  final activeChild = Rxn();
  final studentId = RxnString();
  final studentName = ''.obs;
  final studentDetails = <String, String>{}.obs;
  final busId = RxnString();
  final busLabel = RxnString();

  // Live trip snapshot from GET /api/transport/location-log/trips/live/:busId
  final isOngoing = false.obs;
  final tripId = RxnString();
  final tripStartedAt = Rxn<DateTime>();
  final trackedKm = Rxn<num>();
  final lastLocation = Rxn();

  // Live socket telemetry (`location:update`)
  final speedMps = Rxn<num>();
  final lastUpdatedAt = Rxn<DateTime>();

  StreamSubscription? _updateSub;
  Worker? _selectedChildWorker;
  Worker? _childrenListWorker;
  String? _joinedRoomBusId;

  @override
  void onInit() {
    super.onInit();
    _bindChildrenController();
  }

  void _bindChildrenController() {
    final ctrl = _childrenCtrl;
    if (ctrl == null) return;

    children.assignAll(
      ctrl.children.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
    );

    _childrenListWorker = ever(ctrl.children, (list) {
      children.assignAll(
        list.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
      );
    });

    _selectedChildWorker = ever(ctrl.selectedChild, (raw) {
      if (raw is Map) {
        loadForChildMap(Map<String, dynamic>.from(raw));
      }
    });

    final current = ctrl.selectedChild.value;
    if (current is Map && current.isNotEmpty) {
      loadForChildMap(Map<String, dynamic>.from(current));
    } else if (children.isNotEmpty) {
      loadForChildMap(children.first);
    }
  }

  /// Selects a child from the parent's children list (useful when parent has >1 child).
  Future<void> selectChild(Map<String, dynamic> childMap) async {
    final ctrl = _childrenCtrl;
    if (ctrl != null) {
      ctrl.selectedChild.value = childMap;
    }
    await loadForChildMap(childMap);
  }

  static String? extractBusId(dynamic rawBusField) {
    if (rawBusField == null) return null;
    if (rawBusField is Map) {
      final id = rawBusField['_id'] ?? rawBusField['id'] ?? rawBusField['busId'];
      return id?.toString();
    }
    final str = rawBusField.toString().trim();
    return str.isEmpty ? null : str;
  }

  static String? extractBusLabel(dynamic rawBusField) {
    if (rawBusField is! Map) return null;
    final label = rawBusField['busNumber'] ??
        rawBusField['vehicleNumber'] ??
        rawBusField['busName'] ??
        rawBusField['name'];
    return label?.toString();
  }

  Future<void> loadForChildMap(Map<String, dynamic> childMap) async {
    activeChild.value = childMap;
    errorMessage.value = null;

    final id = (childMap['_id'] ?? childMap['studentId'] ?? childMap['id'])?.toString();
    studentId.value = id;

    final name = (childMap['studentName'] ?? childMap['name'] ?? '').toString().trim();
    studentName.value = name;

    Map<String, dynamic> mergedDoc = Map<String, dynamic>.from(childMap);
    var resolvedBusId = extractBusId(mergedDoc['busId']);

    // If busId isn't present in `selectedChild`, fetch the full student document
    // from StudentRecordController (mirrors new student model with `busId`).
    if ((resolvedBusId == null || resolvedBusId.isEmpty) &&
        id != null &&
        id.isNotEmpty &&
        _studentRecordCtrl != null) {
      final fullDoc = await _studentRecordCtrl!.getStudentById(id);
      if (fullDoc != null) {
        mergedDoc = {...mergedDoc, ...fullDoc};
        activeChild.value = mergedDoc;
        if (studentName.value.isEmpty) {
          studentName.value =
              (mergedDoc['studentName'] ?? mergedDoc['name'] ?? '').toString().trim();
        }
        resolvedBusId = extractBusId(mergedDoc['busId']);
      }
    }

    studentDetails.assignAll(_buildDynamicDetails(mergedDoc));
    busId.value = resolvedBusId;
    busLabel.value = extractBusLabel(mergedDoc['busId']);

    // Reset previous trip state before loading this child's bus
    isOngoing.value = false;
    tripId.value = null;
    tripStartedAt.value = null;
    trackedKm.value = null;
    lastLocation.value = null;
    speedMps.value = null;
    lastUpdatedAt.value = null;

    if (resolvedBusId == null || resolvedBusId.isEmpty) {
      _leaveRoomIfNeeded();
      errorMessage.value = 'No bus is assigned to this student yet.';
      return;
    }

    await loadLiveTripSnapshot(resolvedBusId);
  }

  /// Dynamically reads available fields from the student/child map without hardcoding
  /// a rigid schema—only includes non-empty values.
  Map<String, String> _buildDynamicDetails(Map<String, dynamic> doc) {
    final details = <String, String>{};

    void putIfPresent(String label, dynamic value) {
      if (value == null) return;
      if (value is Map) {
        final text = value['name'] ??
            value['className'] ??
            value['sectionName'] ??
            value['stopName'] ??
            value['title'];
        if (text != null && text.toString().trim().isNotEmpty) {
          details[label] = text.toString().trim();
        }
        return;
      }
      final str = value.toString().trim();
      if (str.isNotEmpty && str != 'null') {
        details[label] = str;
      }
    }

    final mandatory = doc['mandatory'] is Map ? Map<String, dynamic>.from(doc['mandatory']) : null;

    putIfPresent('Admission / SR ID', doc['srId'] ?? doc['admissionNo']);
    putIfPresent('Class', doc['currentClassId'] ?? doc['className'] ?? doc['classId']);
    putIfPresent('Section', doc['currentSectionId'] ?? doc['sectionName'] ?? doc['sectionId']);
    putIfPresent('Pickup / Bus Stop', doc['busStop'] ?? doc['stopName'] ?? doc['busPoint']);
    putIfPresent('Gender', mandatory?['gender'] ?? doc['gender']);
    putIfPresent('Blood Group', doc['bloodGroup']);
    putIfPresent('Status', doc['isActive'] == false ? 'Inactive' : null);

    return details;
  }

  Future<void> loadLiveTripSnapshot(String targetBusId) async {
    isLoading.value = true;
    errorMessage.value = null;

    try {
      final res = await _api.get(LiveTrackingConstants.liveByBus(targetBusId));
      final body =
      res.data is Map ? Map<String, dynamic>.from(res.data) : <String, dynamic>{};

      if (body['ok'] != true) {
        errorMessage.value =
            body['message']?.toString() ?? 'Could not fetch bus trip details.';
        return;
      }

      final activeBusId = body['busId']?.toString() ?? targetBusId;
      busId.value = activeBusId;
      isOngoing.value = body['ongoing'] == true;
      tripId.value = body['tripId']?.toString();

      final rawKm = body['trackedKm'];
      trackedKm.value = rawKm is num ? rawKm : num.tryParse(rawKm?.toString() ?? '');

      final startedRaw = body['tripStartedAt']?.toString();
      tripStartedAt.value =
      startedRaw != null ? DateTime.tryParse(startedRaw)?.toLocal() : null;

      if (body['location'] is Map) {
        final locMap = Map<String, dynamic>.from(body['location']);
        lastLocation.value = locMap;
        if (locMap['timestamp'] != null) {
          lastUpdatedAt.value =
              DateTime.tryParse(locMap['timestamp'].toString())?.toLocal();
        }
      } else {
        lastLocation.value = null;
      }

      if (isOngoing.value) {
        _joinAndListen(activeBusId);
      } else {
        _leaveRoomIfNeeded();
      }
    } catch (_) {
      errorMessage.value = 'Unable to load trip details right now.';
    } finally {
      isLoading.value = false;
    }
  }

  void _joinAndListen(String activeBusId) {
    _socket.ensureConnected();

    if (_joinedRoomBusId != activeBusId) {
      _leaveRoomIfNeeded();
      // Add joinRoom(String busId) / leaveRoom(String busId) on TrackingSocketService
      // emitting LiveTrackingConstants.evJoin ('join') and evLeave ('leave') with 'bus:$busId'.
      _joinedRoomBusId = activeBusId;
    }

    _updateSub ??= _socket.locationUpdates.listen((data) {
      final eventBusId = data['busId']?.toString();
      if (eventBusId != null && busId.value != null && eventBusId != busId.value) {
        return;
      }

      isOngoing.value = true;
      if (data['tripId'] != null) {
        tripId.value = data['tripId'].toString();
      }
      if (data['trackedKm'] != null) {
        trackedKm.value = data['trackedKm'] is num
            ? data['trackedKm'] as num
            : num.tryParse(data['trackedKm'].toString());
      }
      if (data['speed'] != null) {
        speedMps.value = data['speed'] is num
            ? data['speed'] as num
            : num.tryParse(data['speed'].toString());
      }

      lastLocation.value = {
        ...?lastLocation.value,
        'lat': data['lat'] ?? lastLocation.value?['lat'],
        'lng': data['lng'] ?? lastLocation.value?['lng'],
        'timestamp': data['timestamp'] ?? DateTime.now().toIso8601String(),
      };

      lastUpdatedAt.value = data['timestamp'] != null
          ? DateTime.tryParse(data['timestamp'].toString())?.toLocal()
          : DateTime.now();
    });
  }

  void _leaveRoomIfNeeded() {
    _joinedRoomBusId = null;
  }

  @override
  void onClose() {
    _selectedChildWorker?.dispose();
    _childrenListWorker?.dispose();
    _updateSub?.cancel();
    _leaveRoomIfNeeded();
    super.onClose();
  }
}