import 'dart:convert';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';

/// Result of activating modules (from the server) or of a local
/// signature pre-check.
class ActivationResult {
  final bool isValid;
  final String? errorMessage;
  final String? message;
  final String? studentId;
  final String? studentName;
  final String? academicYear;
  final String? newOld;
  final List<String>? unlockedModules;
  final List<String>? newlyUnlocked;
  final DateTime? expiresAt;

  ActivationResult.success({
    this.studentId,
    this.studentName,
    this.academicYear,
    this.newOld,
    this.message,
    required this.unlockedModules,
    this.newlyUnlocked,
    this.expiresAt,
  })  : isValid = true,
        errorMessage = null;

  ActivationResult.failure(this.errorMessage)
      : isValid = false,
        message = null,
        studentId = null,
        studentName = null,
        academicYear = null,
        newOld = null,
        unlockedModules = null,
        newlyUnlocked = null,
        expiresAt = null;

  /// Maps the response of POST /api/studentrecord/v1/activate-modules:
  /// { ok, message, data: { studentName, academicYear, newOld,
  ///   unlockedModules[], newlyUnlocked[] } }
  factory ActivationResult.fromServer(Map<String, dynamic> body) {
    if (body['ok'] != true) {
      return ActivationResult.failure(
        body['message']?.toString() ?? 'Activation failed.',
      );
    }
    final data = (body['data'] as Map?)?.cast<String, dynamic>() ?? {};
    List<String> list(dynamic v) =>
        v is List ? v.map((e) => e.toString()).toList() : <String>[];

    return ActivationResult.success(
      message: body['message']?.toString(),
      studentName: data['studentName']?.toString(),
      academicYear: data['academicYear']?.toString(),
      newOld: data['newOld']?.toString(),
      unlockedModules: list(data['unlockedModules']),
      newlyUnlocked: list(data['newlyUnlocked']),
    );
  }
}

/// OPTIONAL local pre-check of an activation code. The server is the
/// authority (POST activate-modules verifies against the stored key), so
/// the app no longer needs this to unlock anything. Keep it only if you
/// want instant "malformed code" feedback; it needs the public key, which
/// the client can't fetch for all roles, so it's unused by default.
class VerificationService {
  VerificationService._();
  static final VerificationService instance = VerificationService._();

  final _algorithm = Ed25519();

  Future<ActivationResult> verifyActivationCode({
    required String activationCode,
    required String registeredPublicKeyBase64,
  }) async {
    Map<String, dynamic> envelope;
    try {
      envelope = jsonDecode(utf8.decode(base64Decode(activationCode)));
    } catch (_) {
      return ActivationResult.failure('Activation code is malformed.');
    }

    Uint8List payloadBytes;
    Uint8List signatureBytes;
    try {
      payloadBytes = base64Decode(envelope['payload'] as String);
      signatureBytes = base64Decode(envelope['signature'] as String);
    } catch (_) {
      return ActivationResult.failure('Activation code is malformed.');
    }

    late final SimplePublicKey publicKey;
    try {
      publicKey = SimplePublicKey(
        base64Decode(registeredPublicKeyBase64),
        type: KeyPairType.ed25519,
      );
    } catch (_) {
      return ActivationResult.failure('Registered public key is invalid.');
    }

    final signature = Signature(signatureBytes, publicKey: publicKey);
    final isValid = await _algorithm.verify(
      payloadBytes,
      signature: signature,
    );

    if (!isValid) {
      return ActivationResult.failure(
        'Signature does not match. This code was not issued by the '
            'registered device, or it has been tampered with.',
      );
    }

    Map<String, dynamic> payload;
    try {
      payload = jsonDecode(utf8.decode(payloadBytes));
    } catch (_) {
      return ActivationResult.failure('Activation code is malformed.');
    }

    DateTime? expiresAt;
    if (payload['expiresAt'] != null) {
      expiresAt = DateTime.parse(payload['expiresAt'] as String);
      if (DateTime.now().isAfter(expiresAt)) {
        return ActivationResult.failure('This activation code has expired.');
      }
    }

    return ActivationResult.success(
      studentId: payload['studentId'] as String,
      unlockedModules: List<String>.from(payload['modules'] as List),
      expiresAt: expiresAt,
    );
  }
}