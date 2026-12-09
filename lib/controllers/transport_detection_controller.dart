import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart' hide FormData, MultipartFile;
import 'package:school_app/constants/api_constants.dart';
import 'package:school_app/core/theme/app_theme.dart';
import 'package:school_app/services/api_service.dart';

/// Transport Detection Rules & Thresholds — API no. 267 to 269.
/// The school is taken from the logged-in user's token (no schoolId param).
///
/// Response: { success: true, data: config }
/// config = { schoolId, thresholds{...}, misuseWeights{...}, learnedPerRoute[], version, updatedBy }
class TransportDetectionController extends GetxController {
  final ApiService _apiService = Get.find();

  final isLoading = false.obs;
  final config = Rxn<Map<String, dynamic>>();

  /// Keys exactly as in the backend schema.
  static const thresholdKeys = [
    'pingIntervalMovingSec', // min 5
    'pingIntervalStationarySec', // min 15
    'haltRadiusM', // min 10
    'haltMinDurationMin', // min 1
    'routeStopGeofenceRadiusM', // min 10
    'breakNudgeFirstMin', // min 1
    'breakNudgeSecondMin', // min 1
    'breakFlagMin', // min 1
    'autoCloseDepotMin', // min 1
    'routeCorridorWidthM', // min 20
    'adherenceFlagPct', // 0-100
    'fuelEfficiencyDeviationPct', // 0-100
    'odometerGpsGapPct', // 0-100
    'maxTripHours', // min 1
    'escalateUnansweredHours', // min 1
    'learningPeriodSchoolDays', // min 1
  ];

  static const weightKeys = [
    'trackerVsPhoneMismatch',
    'corridorAdherenceAndStops',
    'motionSignature',
    'deviceSignals',
    'rosterSignals',
  ];

  Map<String, dynamic> get thresholds =>
      Map<String, dynamic>.from(config.value?['thresholds'] ?? {});
  Map<String, dynamic> get misuseWeights =>
      Map<String, dynamic>.from(config.value?['misuseWeights'] ?? {});

  void _showSnackbar(String title, String message, Color color) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (Get.isSnackbarOpen != true) {
        Get.snackbar(title, message,
            backgroundColor: color,
            colorText: Colors.white,
            snackPosition: SnackPosition.BOTTOM,
            duration: const Duration(seconds: 3));
      }
    });
  }

  String _errorMessage(Object e, String fallback) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['message'] != null) return data['message'].toString();
      if (e.message != null) return e.message!;
    }
    return fallback;
  }

  // 267 — GET (backend creates defaults if none exist)
  Future<Map<String, dynamic>?> getConfig() async {
    try {
      isLoading.value = true;
      final response = await _apiService.get(ApiConstants.transportDetectionConfig);
      if (response.data['success'] == true) {
        config.value = Map<String, dynamic>.from(response.data['data']);
        return config.value;
      }
      _showSnackbar('Error', response.data['message'] ?? 'Failed to load detection rules', AppTheme.errorRed);
      return null;
    } catch (e) {
      _showSnackbar('Error', _errorMessage(e, 'An error occurred while loading detection rules'), AppTheme.errorRed);
      return null;
    } finally {
      isLoading.value = false;
    }
  }

  // 268 — PUT. Send only changed values. Weights must total 100.
  Future<bool> updateConfig({
    Map<String, num>? thresholds,
    Map<String, num>? misuseWeights,
  }) async {
    if ((thresholds == null || thresholds.isEmpty) &&
        (misuseWeights == null || misuseWeights.isEmpty)) {
      _showSnackbar('Error', 'Nothing to update', AppTheme.errorRed);
      return false;
    }
    if (misuseWeights != null && misuseWeights.isNotEmpty) {
      // Merge with current weights so the total check matches the server's.
      final merged = {...misuseWeights_(), ...misuseWeights};
      final total = merged.values.fold<num>(0, (a, b) => a + b);
      if (total != 100) {
        _showSnackbar('Error', 'Misuse weights must total 100 (now $total)', AppTheme.errorRed);
        return false;
      }
    }
    try {
      isLoading.value = true;
      final response = await _apiService.put(
        ApiConstants.transportDetectionConfig,
        data: {
          if (thresholds != null && thresholds.isNotEmpty) 'thresholds': thresholds,
          if (misuseWeights != null && misuseWeights.isNotEmpty) 'misuseWeights': misuseWeights,
        },
      );
      if (response.data['success'] == true) {
        config.value = Map<String, dynamic>.from(response.data['data']);
        _showSnackbar('Success', 'Thresholds saved', AppTheme.successGreen);
        return true;
      }
      _showSnackbar('Error', response.data['message'] ?? 'Failed to save thresholds', AppTheme.errorRed);
      return false;
    } catch (e) {
      _showSnackbar('Error', _errorMessage(e, 'An error occurred while saving thresholds'), AppTheme.errorRed);
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Map<String, num> misuseWeights_() => {
    for (final e in misuseWeights.entries)
      if (e.value is num) e.key: e.value as num,
  };

  // 269 — POST /reset
  Future<bool> resetConfig() async {
    try {
      isLoading.value = true;
      final response = await _apiService.post(ApiConstants.resetTransportDetectionConfig);
      if (response.data['success'] == true) {
        config.value = Map<String, dynamic>.from(response.data['data']);
        _showSnackbar('Success', 'Reset to default thresholds', AppTheme.successGreen);
        return true;
      }
      _showSnackbar('Error', response.data['message'] ?? 'Failed to reset thresholds', AppTheme.errorRed);
      return false;
    } catch (e) {
      _showSnackbar('Error', _errorMessage(e, 'An error occurred while resetting thresholds'), AppTheme.errorRed);
      return false;
    } finally {
      isLoading.value = false;
    }
  }
}