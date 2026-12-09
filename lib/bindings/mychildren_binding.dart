import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_instance/src/bindings_interface.dart';
import 'package:get/get_instance/src/extension_instance.dart';
import 'package:school_app/controllers/my_children_controller.dart';

class MyChildrenBinding extends Bindings {
  @override
  void dependencies() {
    Get.lazyPut<MyChildrenController>(() => MyChildrenController());
  }
}