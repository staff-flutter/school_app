import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:school_app/controllers/auth_controller.dart';
import '../constants/api_constants.dart';
import '../core/utils/academic_year_utils.dart';
import '../services/api_service.dart';
import '../services/verification_service.dart'; // ActivationResult
import 'package:flutter/services.dart';

/// Activate a student's modules.
///
/// Open this from a student's record/detail screen:
///   Get.to(() => RedeemCodePage(studentId: id, studentName: name, recordId: recordId));
///
/// - Code flow:   POST /api/studentrecord/v1/activate-modules  { code, studentId }
///   The server verifies the code against the school's registered public key.
/// - No-code flow (schools not using the offline app), shown only if
///   [recordId] is supplied:
///   PUT /api/studentrecord/v1/activate-modules/online { schoolId, recordId, academicYear }
class RedeemCodePage extends StatefulWidget {
  final String studentId;
  final String? studentName;
  final String? recordId;

  const RedeemCodePage({
    super.key,
    required this.studentId,
    this.studentName,
    this.recordId,
  });

  @override
  State<RedeemCodePage> createState() => _RedeemCodePageState();
}

class _RedeemCodePageState extends State<RedeemCodePage> {
  final _codeController = TextEditingController();
  final ApiService _api = Get.find<ApiService>();

  bool _verifying = false;
  bool _syncing = false;
  ActivationResult? _result;

  String? get _schoolId => Get.find<AuthController>().schoolId;

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.trim().isEmpty) {
      _snack('Clipboard is empty. Copy the code first.');
      return;
    }
    setState(() => _codeController.text = _cleanCode(text));
  }
  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
  String _cleanCode(String raw) {
    var c = raw
    // zero-width / BOM / non-breaking space
        .replaceAll(RegExp(r'[\u200B-\u200D\uFEFF\u00A0]'), '')
    // all whitespace incl. newlines inside the code
        .replaceAll(RegExp(r'\s+'), '')
    // smart or straight quotes around the code
        .replaceAll(RegExp('^["\'“”‘’]+|["\'“”‘’]+\$'), '');
    return c;
  }
  String _errorFrom(Object e, String fallback) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['message'] != null) {
        return data['message'].toString();
      }
      if (e.response?.statusCode == 403) {
        return 'You do not have permission to do this.';
      }
      return e.message ?? fallback;
    }
    return '$fallback: $e';
  }

  // POST /api/studentrecord/v1/activate-modules
  Future<void> _redeem() async {
    final code = _cleanCode(_codeController.text);
    if (code.isEmpty) {
      _snack('Paste an activation code first');
      return;
    }
    if (!RegExp(r'^DG\.[A-Za-z0-9_-]{20,}$').hasMatch(code)) {
      _snack('This does not look like a valid code. Copy it again, do not type it.');
      return;
    }
    debugPrint('code len=${code.length}, starts=${code.substring(0, 6)}');
    debugPrint('studentId=${widget.studentId}');
    debugPrint('url=${ApiConstants.activateModules}');
    setState(() {
      _verifying = true;
      _result = null;
    });

    try {
      final res = await _api.post(
        ApiConstants.activateModules,
        data: {'code': code, 'studentId': widget.studentId},
      );

      debugPrint('✅ status=${res.statusCode}');
      debugPrint('✅ response=${res.data}');

      final body = Map<String, dynamic>.from(res.data as Map);
      if (!mounted) return;
      setState(() {
        _result = ActivationResult.fromServer(body);
        _verifying = false;
      });
      if (_result!.isValid) _codeController.clear();
    } catch (e) {
      if (e is DioException) {
        debugPrint('❌ status=${e.response?.statusCode}');
        debugPrint('❌ response=${e.response?.data}');
        debugPrint('❌ url=${e.requestOptions.uri}');
        debugPrint('❌ sent=${e.requestOptions.data}');
      } else {
        debugPrint('❌ error=$e');
      }
      if (!mounted) return;
      setState(() {
        _result = ActivationResult.failure(_errorFrom(e, 'Activation failed'));
        _verifying = false;
      });
    }
  }

  // PUT /api/studentrecord/v1/activate-modules/online
  Future<void> _unlockWithoutCode() async {
    final schoolId = _schoolId;
    final recordId = widget.recordId;
    if (schoolId == null || recordId == null) {
      _snack('Missing school or student record');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unlock without code?'),
        content: const Text(
          'This unlocks modules based on the fees already paid, without an '
              'activation code. Use it only for schools not using the offline app.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Unlock'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() {
      _syncing = true;
      _result = null;
    });

    try {
      final res = await _api.put(
        ApiConstants.activateModulesOnline,
        data: {
          'schoolId': schoolId,
          'recordId': recordId,
          'academicYear': AcademicYearUtils.getCurrentAcademicYear(),
        },
      );

      final body = Map<String, dynamic>.from(res.data as Map);
      if (!mounted) return;
      setState(() {
        _result = body['ok'] == true
            ? ActivationResult.fromServer(body)
            : ActivationResult.failure(
            body['message']?.toString() ?? 'Unlock failed.');
        _syncing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _result = ActivationResult.failure(_errorFrom(e, 'Unlock failed'));
        _syncing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final busy = _verifying || _syncing;

    return Scaffold(
      appBar: AppBar(title: const Text('Enter Activation Code')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: ListView(
          children: [
            if (widget.studentName != null) ...[
              Text(
                'Student: ${widget.studentName}',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: _codeController,
              maxLines: 4,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                labelText: 'Activation code',
                hintText: 'Paste the code from the offline app here',
                border: OutlineInputBorder(),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: busy ? null : _paste,
                icon: const Icon(Icons.paste, size: 18),
                label: const Text('Paste'),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: busy ? null : _redeem,
              child: _verifying
                  ? const SizedBox(
                height: 16,
                width: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
                  : const Text('Verify & Unlock'),
            ),
            if (widget.recordId != null) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: busy ? null : _unlockWithoutCode,
                child: _syncing
                    ? const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
                    : const Text('Unlock without code (online school)'),
              ),
            ],
            if (result != null) ...[
              const SizedBox(height: 24),
              if (result.isValid)
                _SuccessCard(result: result)
              else
                _ErrorCard(message: result.errorMessage!),
            ],
          ],
        ),
      ),
    );
  }
}

class _SuccessCard extends StatelessWidget {
  final ActivationResult result;

  const _SuccessCard({required this.result});

  @override
  Widget build(BuildContext context) {
    final newly = result.newlyUnlocked ?? const <String>[];
    final all = result.unlockedModules ?? const <String>[];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.green.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.check_circle, color: Colors.green),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  result.message ?? 'Modules activated',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (result.studentName != null)
            Text('Student: ${result.studentName}'),
          if (result.academicYear != null)
            Text('Academic year: ${result.academicYear}'),
          if (result.newOld != null)
            Text('Admission type: ${result.newOld}'),
          const SizedBox(height: 12),
          if (newly.isNotEmpty) ...[
            const Text(
              'Newly unlocked:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: newly
                  .map((m) => Chip(
                label: Text(m),
                backgroundColor: Colors.green.shade100,
              ))
                  .toList(),
            ),
            const SizedBox(height: 12),
          ] else
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'No new modules — everything in this code was already unlocked.',
                style: TextStyle(color: Colors.black54),
              ),
            ),
          const Text(
            'All unlocked modules:',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: all.map((m) => Chip(label: Text(m))).toList(),
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final String message;

  const _ErrorCard({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: Colors.red),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }
}