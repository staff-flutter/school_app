import 'package:flutter/material.dart';
import 'package:get/get.dart';

class ModuleLockedPage extends StatelessWidget {
  final String moduleName;
  const ModuleLockedPage({super.key, required this.moduleName});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(moduleName)),
      body: Center(
        child: Container(
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFDDE6F5)),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircleAvatar(
              radius: 28,
              backgroundColor: Color(0xFFE0E7FF),
              child: Icon(Icons.lock, color: Color(0xFF1A2A3A)),
            ),
            const SizedBox(height: 16),
            Text("$moduleName isn't available yet",
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            const Text(
              "This section hasn't been enabled for your ward this academic year. "
                  "Please reach out to the school staff if you'd like access to it.",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => Get.back(),
              icon: const Icon(Icons.arrow_back, size: 16),
              label: const Text('Go Back'),
            ),
          ]),
        ),
      ),
    );
  }
}