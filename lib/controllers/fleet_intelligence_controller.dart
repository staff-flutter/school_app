import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart' hide FormData, MultipartFile;
import 'package:school_app/constants/api_constants.dart';
import 'package:school_app/core/theme/app_theme.dart';
import 'package:school_app/services/api_service.dart';

/// Fleet Intelligence — API no. 270 to 273 (all GET).
/// Query for all: schoolId (required), rangeType (day|week|month…, default
/// month), startDate, endDate (optional, ISO yyyy-MM-dd).
/// The screen's Week / Month toggle maps to rangeType 'week' / 'month'.
class FleetIntelligenceController extends GetxController {
  final ApiService _apiService = Get.find();

  final isLoading = false.obs;

  /// 270 → { totalGpsKm, tripsLogged, avgKmPerTrip }
  final kpis = Rxn<Map<String, dynamic>>();

  /// 271 → list + thresholdPct + flaggedCount
  final kmDiscrepancy = <dynamic>[].obs;
  final discrepancyThresholdPct = Rxn<num>();
  final discrepancyFlaggedCount = 0.obs;

  /// 272 → { totalKmRun, totalTrackedKm, tripsCompared }
  final kmComparison = Rxn<Map<String, dynamic>>();

  /// 273 → watchlist rows + deviationThresholdPct
  final watchlist = <dynamic>[].obs;
  final deviationThresholdPct = Rxn<num>();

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

  Map<String, dynamic> _query(String schoolId, String? rangeType, String? startDate, String? endDate) => {
    'schoolId': schoolId,
    if (rangeType != null) 'rangeType': rangeType,
    if (startDate != null) 'startDate': startDate,
    if (endDate != null) 'endDate': endDate,
  };

  // 270
  Future<void> getKpis(String schoolId, {String? rangeType, String? startDate, String? endDate}) async {
    try {
      isLoading.value = true;
      final r = await _apiService.get(ApiConstants.fleetIntelligenceKpis,
          queryParameters: _query(schoolId, rangeType, startDate, endDate));
      if (r.data['ok'] == true) {
        kpis.value = Map<String, dynamic>.from(r.data['data'] ?? {});
      } else {
        _showSnackbar('Error', r.data['message'] ?? 'Failed to load fleet KPIs', AppTheme.errorRed);
      }
    } catch (e) {
      _showSnackbar('Error', _errorMessage(e, 'An error occurred while loading fleet KPIs'), AppTheme.errorRed);
    } finally {
      isLoading.value = false;
    }
  }

  // 271
  Future<void> getKmDiscrepancy(String schoolId, {String? rangeType, String? startDate, String? endDate}) async {
    try {
      isLoading.value = true;
      final r = await _apiService.get(ApiConstants.fleetIntelligenceKmDiscrepancy,
          queryParameters: _query(schoolId, rangeType, startDate, endDate));
      if (r.data['ok'] == true) {
        final d = r.data['data'];
        kmDiscrepancy.value = d is List ? d : [];
        discrepancyThresholdPct.value = r.data['thresholdPct'];
        discrepancyFlaggedCount.value = (r.data['flaggedCount'] ?? 0) as int;
      } else {
        _showSnackbar('Error', r.data['message'] ?? 'Failed to load km discrepancy', AppTheme.errorRed);
      }
    } catch (e) {
      _showSnackbar('Error', _errorMessage(e, 'An error occurred while loading km discrepancy'), AppTheme.errorRed);
    } finally {
      isLoading.value = false;
    }
  }

  // 272
  Future<void> getKmComparisonSummary(String schoolId, {String? rangeType, String? startDate, String? endDate}) async {
    try {
      isLoading.value = true;
      final r = await _apiService.get(ApiConstants.fleetIntelligenceKmComparisonSummary,
          queryParameters: _query(schoolId, rangeType, startDate, endDate));
      if (r.data['ok'] == true) {
        kmComparison.value = Map<String, dynamic>.from(r.data['data'] ?? {});
      } else {
        _showSnackbar('Error', r.data['message'] ?? 'Failed to load km comparison', AppTheme.errorRed);
      }
    } catch (e) {
      _showSnackbar('Error', _errorMessage(e, 'An error occurred while loading km comparison'), AppTheme.errorRed);
    } finally {
      isLoading.value = false;
    }
  }

  // 273
  Future<void> getWatchlist(String schoolId, {String? rangeType, String? startDate, String? endDate}) async {
    try {
      isLoading.value = true;
      final r = await _apiService.get(ApiConstants.fleetIntelligenceWatchlist,
          queryParameters: _query(schoolId, rangeType, startDate, endDate));
      if (r.data['ok'] == true) {
        final d = r.data['watchlist'] ?? r.data['data'];
        watchlist.value = d is List ? d : [];
        deviationThresholdPct.value = r.data['deviationThresholdPct'];
      } else {
        _showSnackbar('Error', r.data['message'] ?? 'Failed to load watchlist', AppTheme.errorRed);
      }
    } catch (e) {
      _showSnackbar('Error', _errorMessage(e, 'An error occurred while loading watchlist'), AppTheme.errorRed);
    } finally {
      isLoading.value = false;
    }
  }

  /// Loads everything the Fleet Intelligence tab needs in one go.
  Future<void> loadAll(String schoolId, {String rangeType = 'week'}) async {
    await Future.wait([
      getKpis(schoolId, rangeType: rangeType),
      getKmDiscrepancy(schoolId, rangeType: rangeType),
      getKmComparisonSummary(schoolId, rangeType: rangeType),
      getWatchlist(schoolId, rangeType: rangeType),
    ]);
  }
}