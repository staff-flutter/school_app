// Live Bus Location Tracking
//
// Owns the trip state and the GPS stream. Registered PERMANENTLY so tracking
// keeps running when the driver leaves the tab, switches apps or locks the
// screen. Background survival comes from geolocator's Android foreground
// service (persistent notification), which keeps this app process alive.
//
// NO POP-UPS: this controller never shows snackbars, toasts or dialogs.
// Everything the driver needs to know is exposed as state, and the screen
// shows it inline with animations:
//   • notice            -> inline error / info banner (auto-clears)
//   • existingTripId    -> "trip already running" card (Resume / End)
//   • permissionTip     -> inline "Allow all the time" hint card
//   • endedTripId       -> trip-completed card with the odometer form
// Success needs no message: the screen itself changes (button turns red, live
// card slides in, etc.).

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:get/get.dart' hide Response;
import 'package:permission_handler/permission_handler.dart';

import 'package:school_app/constants/api_constants.dart';
import 'package:school_app/constants/live_tracking_constants.dart';
import 'package:school_app/controllers/auth_controller.dart'; // VERIFY PATH
import 'package:school_app/services/api_service.dart'; // VERIFY PATH
import 'package:school_app/services/tracking_socket_service.dart';

enum NoticeKind { error, info }

/// A short inline message for the screen (replaces snackbars).
class TripNotice {
  final int id;
  final NoticeKind kind;
  final String text;
  const TripNotice(this.id, this.kind, this.text);
}

class TripTrackingController extends GetxController {
  static TripTrackingController get to {
    if (!Get.isRegistered<TripTrackingController>()) {
      Get.put(TripTrackingController(), permanent: true);
    }
    return Get.find<TripTrackingController>();
  }

  final _api = Get.find<ApiService>();
  final _socket = TrackingSocketService.to;

  // ── UI state ──────────────────────────────────────────────────────────────
  final tripId = RxnString();
  final busId = RxnString();
  final tripStartedAt = Rxn<DateTime>();
  final isBusy = false.obs;
  final pingsSent = 0.obs;
  final lastPingAt = Rxn<DateTime>();
  final isIdleMode = false.obs; // true = 60 s interval

  /// Set to the trip id each time a trip is ended successfully, so the UI can
  /// ask for odometer readings (224C). The UI resets it to null.
  final endedTripId = RxnString();

  /// Inline message for the screen (errors / info). Auto-clears after 6 s.
  final notice = Rxn<TripNotice>();

  /// The server said this bus already has an ongoing trip (409). The screen
  /// shows a Resume / End card for it.
  final existingTripId = RxnString();

  /// True when "Allow all the time" was not granted (inline hint on screen).
  final permissionTip = false.obs;

  bool get isTripActive => tripId.value != null;

  // ── internals ─────────────────────────────────────────────────────────────
  StreamSubscription<Position>? _gpsSub;
  DateTime? _lastSentAt;
  DateTime? _slowSince;
  int _noticeSeq = 0;

  void _say(NoticeKind kind, String text) {
    final id = ++_noticeSeq;
    notice.value = TripNotice(id, kind, text);
    Future.delayed(const Duration(seconds: 6), () {
      if (notice.value?.id == id) notice.value = null;
    });
  }

  void _err(String text) => _say(NoticeKind.error, text);

  /// Best human message from an exception / response, else [fallback].
  String _msg(Object? e, String fallback) {
    if (e is DioException) {
      final d = e.response?.data;
      if (d is Map && d['message'] is String && (d['message'] as String).isNotEmpty) {
        return d['message'] as String;
      }
      if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout) {
        return 'No connection. Check your internet and try again.';
      }
    } else if (e is Map && e['message'] is String) {
      return e['message'] as String;
    }
    return fallback;
  }

  /// Opens the app's system settings page (for the "Allow all the time" tip).
  Future<void> openSettings() => openAppSettings();

  // ══════════════════════════════════════════════════════════════════════════
  // START
  // ══════════════════════════════════════════════════════════════════════════
  Future<void> startTrip({
    required String schoolId,
    required String busId,
    required String academicYear,
  }) async {
    if (isBusy.value || isTripActive) return;
    isBusy.value = true;
    notice.value = null;
    try {
      // Permissions are checked BEFORE creating the trip, so we never create
      // an "ongoing" trip on the server that cannot send any location.
      if (!await _ensurePermissions()) return;

      // schoolId is passed in by the screen (a correspondent's school is the
      // one selected in SchoolController, not necessarily user.schoolId).
      final user = Get.find<AuthController>().user.value;
      if (user == null || schoolId.isEmpty) {
        _err('Session expired. Please log in again.');
        return;
      }

      final res = await _api.post(LiveTrackingConstants.startTrip, data: {
        'schoolId': schoolId,
        'busId': busId,
        'enteredBy': user.id,
        'academicYear': academicYear,
      });

      final id = res.data?['tripId']?.toString();
      if (id == null) {
        _err(_msg(res.data, 'Could not start the trip. Please try again.'));
        return;
      }
      await _beginTracking(id, busId);
    } on DioException catch (e) {
      if (e.response?.statusCode == 409) {
        _handleAlreadyOngoing(e);
      } else {
        _err(_msg(e, 'Could not start the trip. Please try again.'));
      }
    } catch (e) {
      _err(_msg(e, 'Could not start the trip. Please try again.'));
    } finally {
      isBusy.value = false;
    }
  }

  /// 409 = this bus already has an ongoing trip (e.g. the app was closed
  /// mid-trip; tripId is not persisted in this version). The server returns
  /// that tripId, so the screen offers Resume / End — otherwise the bus
  /// would be stuck and no new trip could ever be started from the app.
  void _handleAlreadyOngoing(DioException e) {
    final existingId = (e.response?.data is Map)
        ? e.response!.data['tripId']?.toString()
        : null;
    if (existingId == null) {
      _err(_msg(e, 'This bus already has an ongoing trip.'));
      return;
    }
    existingTripId.value = existingId;
  }

  Future<void> _beginTracking(String id, String bus) async {
    tripId.value = id;
    busId.value = bus;
    existingTripId.value = null;
    tripStartedAt.value = DateTime.now();
    pingsSent.value = 0;
    lastPingAt.value = null;
    _lastSentAt = null;
    _slowSince = null;
    isIdleMode.value = false;

    _socket.ensureConnected();

    final settings = AndroidSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 0, // time-based; server does the distance maths
      intervalDuration: LiveTrackingConstants.movingInterval,
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'Trip in progress',
        notificationText: 'Sharing live bus location with school',
        enableWakeLock: true,
      ),
    );

    await _gpsSub?.cancel();
    _gpsSub = Geolocator.getPositionStream(locationSettings: settings).listen(
      _onPosition,
      onError: (e) => _err('Location signal lost. Check that GPS is on.'),
    );
  }

  /// Raw point → ping. No distance maths here (server does it).
  /// Sends every 15 s while moving; every 60 s after 2 min below 3.6 km/h.
  void _onPosition(Position p) {
    final id = tripId.value;
    final bus = busId.value;
    if (id == null || bus == null) return; // only between start and end

    final now = DateTime.now();
    final speed = p.speed < 0 ? 0.0 : p.speed; // m/s

    if (speed < LiveTrackingConstants.idleSpeedMps) {
      _slowSince ??= now;
    } else {
      _slowSince = null;
    }
    isIdleMode.value = _slowSince != null &&
        now.difference(_slowSince!) >= LiveTrackingConstants.idleAfter;

    final interval = isIdleMode.value
        ? LiveTrackingConstants.idleInterval
        : LiveTrackingConstants.movingInterval;

    // 1-second tolerance so a 14.9 s GPS tick is not skipped.
    if (_lastSentAt != null &&
        now.difference(_lastSentAt!) < interval - const Duration(seconds: 1)) {
      return;
    }

    _socket.emitPing({
      'tripId': id,
      'busId': bus,
      'lat': p.latitude,
      'lng': p.longitude,
      'speed': speed, // metres/second (raw from GPS)
      'accuracy': p.accuracy, // metres
      'timestamp': p.timestamp.toUtc().toIso8601String(),
    });

    _lastSentAt = now;
    lastPingAt.value = now;
    pingsSent.value++;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // END
  // ══════════════════════════════════════════════════════════════════════════
  Future<void> endTrip() async {
    final id = tripId.value;
    if (id == null || isBusy.value) return;
    isBusy.value = true;
    notice.value = null;
    try {
      await _stopStream(); // stop pings first
      await _callEnd(id);
    } finally {
      isBusy.value = false;
    }
  }

  Future<void> _callEnd(String id) async {
    try {
      await _api.post(LiveTrackingConstants.endTrip(id));
      _clearState();
      existingTripId.value = null;
      endedTripId.value = id; // the screen shows the "trip completed" card
    } catch (e) {
      // Keep tripId so the button stays "End trip" and the user can retry.
      _err(_msg(e, 'Could not end the trip. Please try again.'));
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  // RECOVER A TRIP THE APP LOST TRACK OF (app restarted mid-trip)
  // ══════════════════════════════════════════════════════════════════════════

  /// Looks for an ongoing trip of [busId] in the Daily Trip Log list.
  /// Calls the API directly so it does NOT overwrite TransportController's
  /// shared dailyTripLogs list (the directory screen uses that).
  Future<Map<String, dynamic>?> findOngoingTrip({
    required String schoolId,
    required String busId,
    required String academicYear,
  }) async {
    try {
      final res = await _api.get(ApiConstants.getAllDailyTripLogs,
          queryParameters: {
            'schoolId': schoolId,
            'busId': busId,
            'academicYear': academicYear,
            'page': 1,
            'limit': 20,
          });
      if (res.data?['ok'] != true) return null;
      for (final raw in (res.data['data'] as List? ?? [])) {
        if (raw is! Map || raw['tripStatus']?.toString() != 'ongoing') continue;
        final bus = raw['busId'];
        final logBusId = bus is Map ? bus['_id']?.toString() : bus?.toString();
        if (logBusId == busId) return Map<String, dynamic>.from(raw);
      }
    } catch (_) {}
    return null;
  }

  Future<String?> findOngoingTripId({
    required String schoolId,
    required String busId,
    required String academicYear,
  }) async =>
      (await findOngoingTrip(
          schoolId: schoolId, busId: busId, academicYear: academicYear))?['_id']
          ?.toString();

  /// Resume GPS sharing for a trip that is already "ongoing" on the server.
  Future<void> resumeTrip({required String tripId, required String busId}) async {
    if (isBusy.value || isTripActive) return;
    isBusy.value = true;
    notice.value = null;
    try {
      if (!await _ensurePermissions()) return;
      await _beginTracking(tripId, busId);
    } catch (e) {
      _err(_msg(e, 'Could not resume tracking. Please try again.'));
    } finally {
      isBusy.value = false;
    }
  }

  /// End a trip this phone is not tracking (found via [findOngoingTripId]).
  Future<void> endOngoingTrip(String id) async {
    if (isBusy.value) return;
    isBusy.value = true;
    notice.value = null;
    try {
      await _callEnd(id);
    } finally {
      isBusy.value = false;
    }
  }

  // ══════════════════════════════════════════════════════════════════════════
  // ODOMETER (224C) — the server computes kmRun and the discrepancy flag
  // ══════════════════════════════════════════════════════════════════════════
  Future<Map<String, dynamic>?> submitOdometer({
    required String tripId,
    required num opening,
    required num closing,
  }) async {
    try {
      final res = await _api.dio.patch(
        LiveTrackingConstants.odometer(tripId),
        data: {'openingOdometer': opening, 'closingOdometer': closing},
      );
      if (res.data is Map && res.data['ok'] == true) {
        final trip = res.data['trip'];
        return trip is Map ? Map<String, dynamic>.from(trip) : <String, dynamic>{};
      }
      _err(_msg(res.data, 'Could not save the odometer readings.'));
      return null;
    } catch (e) {
      _err(_msg(e, 'Could not save the odometer readings.'));
      return null;
    }
  }

  Future<void> _stopStream() async {
    await _gpsSub?.cancel();
    _gpsSub = null;
    _socket.clearQueue();
  }

  void _clearState() {
    tripId.value = null;
    busId.value = null;
    tripStartedAt.value = null;
    _lastSentAt = null;
    _slowSince = null;
    isIdleMode.value = false;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // PERMISSIONS (the system permission sheets themselves are Android's)
  // ══════════════════════════════════════════════════════════════════════════
  Future<bool> _ensurePermissions() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      _err('Please turn on GPS / Location and try again.');
      await Geolocator.openLocationSettings();
      return false;
    }

    // 1. Fine location
    var fine = await Permission.location.request();
    if (!fine.isGranted) {
      _err('Location permission is needed to share the bus location.');
      if (fine.isPermanentlyDenied) await openAppSettings();
      return false;
    }

    // 2. Background ("Allow all the time"). On Android 11+ this opens the
    //    system settings page. If refused, we still continue: the foreground
    //    service (persistent notification) keeps tracking alive. The screen
    //    shows an inline tip instead of a popup.
    final always = await Permission.locationAlways.request();
    permissionTip.value = !always.isGranted;

    // 3. Android 13+ needs this for the persistent notification to be visible.
    await Permission.notification.request();
    return true;
  }

  @override
  void onClose() {
    _gpsSub?.cancel();
    super.onClose();
  }
}