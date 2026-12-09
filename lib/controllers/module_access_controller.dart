import 'dart:convert';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:school_app/controllers/auth_controller.dart';
import 'package:school_app/constants/api_constants.dart';

class ModuleAccessController extends GetxController {
  final unlocked = <String>{}.obs;
  final isLoading = false.obs;

  bool isUnlocked(String key) => unlocked.contains(key.toUpperCase());

  Future<void> loadForStudent(String studentId) async {
    try {
      isLoading.value = true;
      unlocked.clear();

      final auth = Get.find<AuthController>();
      final token = auth.storage.read('token');
      final schoolId = auth.user.value?.schoolId;
      if (schoolId == null || studentId.isEmpty) return;

      final res = await http.get(
        Uri.parse('${ApiConstants.baseUrl}/api/studentrecord/v1/getrecord/$schoolId/$studentId'),
        headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
      );
      if (res.statusCode != 200) return;

      final data = jsonDecode(res.body)['data'];
      final record = (data is Map && data['record'] is Map) ? data['record'] : data;
      final list = (record is Map ? record['unlockedModules'] : null) as List? ?? [];
      unlocked.addAll(list.map((e) => e.toString().toUpperCase()));
    } catch (_) {
      // stays empty -> modules locked
    } finally {
      isLoading.value = false;
    }
  }
}