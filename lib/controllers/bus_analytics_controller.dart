import 'package:dio/dio.dart';
import 'package:get/get.dart' hide Response;
import 'package:school_app/constants/api_constants.dart';
import 'package:school_app/services/api_service.dart';

/// Single-bus analytics: Daily Trip Log (209B) and Fuel Log (214B).
/// Kept separate from TransportController so the shared lists/loading flags
/// there are not disturbed. Errors are exposed as state (no snackbars).
class BusAnalyticsController extends GetxController {
  final ApiService _api = Get.find();

  final isLoading = false.obs;
  final tripError = RxnString();
  final fuelError = RxnString();
  final tripData = Rxn<dynamic>();
  final fuelData = Rxn<dynamic>();

  String _msg(Object e, String fb) {
    if (e is DioException) {
      final d = e.response?.data;
      if (d is Map && d['message'] != null) return d['message'].toString();
      if (e.message != null) return e.message!;
    }
    return fb;
  }

  Future<void> load(String busId) async {
    isLoading.value = true;
    tripError.value = null;
    fuelError.value = null;
    tripData.value = null;
    fuelData.value = null;
    // 209B and 214B are independent: one failing must not hide the other.
    await Future.wait([
          () async {
        try {
          final r = await _api.get('${ApiConstants.getDailyTripLogAnalyticsByBus}/$busId');
          if (r.data['ok'] == true) {
            tripData.value = r.data['data'];
          } else {
            tripError.value = r.data['message']?.toString() ?? 'Failed to load trip analytics';
          }
        } catch (e) {
          tripError.value = _msg(e, 'Failed to load trip analytics');
        }
      }(),
          () async {
        try {
          final r = await _api.get('${ApiConstants.getFuelLogAnalyticsByBus}/$busId');
          if (r.data['ok'] == true) {
            fuelData.value = r.data['data'];
          } else {
            fuelError.value = r.data['message']?.toString() ?? 'Failed to load fuel analytics';
          }
        } catch (e) {
          fuelError.value = _msg(e, 'Failed to load fuel analytics');
        }
      }(),
    ]);
    isLoading.value = false;
  }
}