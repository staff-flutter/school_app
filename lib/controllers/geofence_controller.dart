import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart' hide FormData, MultipartFile;
import 'package:school_app/constants/api_constants.dart';
import 'package:school_app/core/theme/app_theme.dart';
import 'package:school_app/services/api_service.dart';

/// Geofence module — API no. 261 to 266.
/// Roles: correspondent, administrator, principal, viceprincipal.
///
/// Geofence `type` values come from the backend's TYPE_TO_TAG keys
/// (screens show: School, Depot, Workshop, Fuel pump, Approved meal halt).
/// Pass the exact key strings the backend expects.
/// `activeHours` format: { 'start': 'HH:mm', 'end': 'HH:mm' } (optional).
class GeofenceController extends GetxController {
  final ApiService _apiService = Get.find();

  final isLoading = false.obs;
  final geofences = <Map<String, dynamic>>[].obs;
  final currentGeofence = Rxn<Map<String, dynamic>>();
  final containingGeofences = <Map<String, dynamic>>[].obs;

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

  // 261 — POST /api/transport/geofence
  Future<bool> createGeofence({
    required String schoolId,
    required String name,
    required String type,
    required String mapsUrl,
    num? radiusM, // optional: backend applies a default per type
    Map<String, String?>? activeHours, // {start, end}
  }) async {
    try {
      isLoading.value = true;
      final response = await _apiService.post(ApiConstants.createGeofence, data: {
        'schoolId': schoolId,
        'name': name,
        'type': type,
        'mapsUrl': mapsUrl,
        if (radiusM != null) 'radiusM': radiusM,
        if (activeHours != null) 'activeHours': activeHours,
      });
      if (response.data['ok'] == true) {
        _showSnackbar('Success', response.data['message'] ?? 'Geofence created successfully', AppTheme.successGreen);
        return true;
      }
      _showSnackbar('Error', response.data['message'] ?? 'Failed to create geofence', AppTheme.errorRed);
      return false;
    } catch (e) {
      _showSnackbar('Error', _errorMessage(e, 'An error occurred while creating geofence'), AppTheme.errorRed);
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  // 262 — GET /api/transport/geofence/:schoolId?type=&isActive=
  Future<void> getGeofences(String schoolId, {String? type, bool? isActive}) async {
    try {
      isLoading.value = true;
      final response = await _apiService.get(
        '${ApiConstants.getAllGeofences}/$schoolId',
        queryParameters: {
          if (type != null) 'type': type,
          if (isActive != null) 'isActive': isActive,
        },
      );
      if (response.data['ok'] == true) {
        geofences.value = List<Map<String, dynamic>>.from(response.data['data'] ?? []);
      } else {
        _showSnackbar('Error', response.data['message'] ?? 'Failed to load geofences', AppTheme.errorRed);
      }
    } catch (e) {
      _showSnackbar('Error', _errorMessage(e, 'An error occurred while loading geofences'), AppTheme.errorRed);
    } finally {
      isLoading.value = false;
    }
  }

  // 263 — GET /api/transport/geofence/:id
  Future<Map<String, dynamic>?> getGeofenceById(String id) async {
    try {
      isLoading.value = true;
      final response = await _apiService.get('${ApiConstants.getGeofence}/$id');
      if (response.data['ok'] == true) {
        currentGeofence.value = response.data['data'];
        return response.data['data'];
      }
      _showSnackbar('Error', response.data['message'] ?? 'Failed to load geofence', AppTheme.errorRed);
      return null;
    } catch (e) {
      _showSnackbar('Error', _errorMessage(e, 'An error occurred while loading geofence'), AppTheme.errorRed);
      return null;
    } finally {
      isLoading.value = false;
    }
  }

  // 264 — PUT /api/transport/geofence/:schoolId/:id
  // Auto-generated route-stop geofences cannot be modified through this API.
  Future<bool> updateGeofence({
    required String schoolId,
    required String id,
    String? name,
    String? mapsUrl,
    num? radiusM,
    Map<String, String?>? activeHours,
    bool? isActive,
  }) async {
    try {
      isLoading.value = true;
      final response = await _apiService.put(
        '${ApiConstants.updateGeofence}/$schoolId/$id',
        data: {
          if (name != null) 'name': name,
          if (mapsUrl != null) 'mapsUrl': mapsUrl,
          if (radiusM != null) 'radiusM': radiusM,
          if (activeHours != null) 'activeHours': activeHours,
          if (isActive != null) 'isActive': isActive,
        },
      );
      if (response.data['ok'] == true) {
        _showSnackbar('Success', response.data['message'] ?? 'Geofence updated successfully', AppTheme.successGreen);
        return true;
      }
      _showSnackbar('Error', response.data['message'] ?? 'Failed to update geofence', AppTheme.errorRed);
      return false;
    } catch (e) {
      _showSnackbar('Error', _errorMessage(e, 'An error occurred while updating geofence'), AppTheme.errorRed);
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  // 265 — DELETE /api/transport/geofence/:id
  Future<bool> deleteGeofence(String id) async {
    try {
      isLoading.value = true;
      final response = await _apiService.delete('${ApiConstants.deleteGeofence}/$id');
      if (response.statusCode == 200) {
        _showSnackbar('Success', response.data['message'] ?? 'Geofence deleted successfully', AppTheme.successGreen);
        return true;
      }
      _showSnackbar('Error', response.data['message'] ?? 'Failed to delete geofence', AppTheme.errorRed);
      return false;
    } catch (e) {
      _showSnackbar('Error', _errorMessage(e, 'An error occurred while deleting geofence'), AppTheme.errorRed);
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  // 266 — GET /api/transport/geofence/check/contains?lat=&lng=
  // Which geofences (school/depot/workshop/fuel pump/halt) contain this point.
  Future<List<Map<String, dynamic>>> checkContains({
    required double lat,
    required double lng,
  }) async {
    try {
      final response = await _apiService.get(
        ApiConstants.checkGeofenceContains,
        queryParameters: {'lat': lat, 'lng': lng},
      );
      if (response.data['ok'] == true) {
        containingGeofences.value = List<Map<String, dynamic>>.from(response.data['data'] ?? []);
        return containingGeofences;
      }
      _showSnackbar('Error', response.data['message'] ?? 'Failed to check geofences', AppTheme.errorRed);
      return [];
    } catch (e) {
      _showSnackbar('Error', _errorMessage(e, 'An error occurred while checking geofences'), AppTheme.errorRed);
      return [];
    }
  }
}