import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';

/// One-way salted PBKDF2-HMAC-SHA256 PIN hashing and brute-force lockout policy.
class PinSecurityHelper {
  static const int pbkdf2Iterations = 30000;
  static const int maxFailedAttempts = 5;
  static const int baseLockoutSeconds = 30;

  static final RegExp _validPinRegex = RegExp(r'^\d{4,6}$');

  /// Validates that a PIN consists strictly of 4 to 6 digits.
  static bool isValidPinFormat(String pin) {
    return _validPinRegex.hasMatch(pin.trim());
  }

  /// Generates a cryptographically secure 16-byte hex salt.
  static String generateSaltHex() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return _bytesToHex(bytes);
  }

  /// Derives a 256-bit one-way key using PBKDF2-HMAC-SHA256.
  static String hashPin(String pin, String saltHex) {
    final passwordBytes = utf8.encode(pin.trim());
    final saltBytes = _hexToBytes(saltHex);
    final hmac = Hmac(sha256, passwordBytes);

    // Block 1 (32-byte output = 256 bits)
    final initialInput = <int>[...saltBytes, 0, 0, 0, 1];
    var u = hmac.convert(initialInput).bytes;
    final output = List<int>.from(u);

    for (int i = 1; i < pbkdf2Iterations; i++) {
      u = hmac.convert(u).bytes;
      for (int j = 0; j < output.length; j++) {
        output[j] ^= u[j];
      }
    }
    return _bytesToHex(output);
  }

  /// Constant-time verification of [candidatePin] against [expectedHashHex] and [saltHex].
  static bool verifyPin({
    required String candidatePin,
    required String expectedHashHex,
    required String saltHex,
  }) {
    if (expectedHashHex.isEmpty || saltHex.isEmpty) return false;
    if (!isValidPinFormat(candidatePin)) return false;
    final computedHex = hashPin(candidatePin, saltHex);
    return _constantTimeEquals(computedHex, expectedHashHex);
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    int diff = 0;
    for (int i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  static String _bytesToHex(List<int> bytes) {
    final sb = StringBuffer();
    for (final b in bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  static List<int> _hexToBytes(String hex) {
    final clean = hex.trim();
    if (clean.length.isOdd) return utf8.encode(clean);
    final out = <int>[];
    for (int i = 0; i < clean.length; i += 2) {
      final val = int.tryParse(clean.substring(i, i + 2), radix: 16);
      if (val == null) return utf8.encode(clean);
      out.add(val);
    }
    return out;
  }
}
