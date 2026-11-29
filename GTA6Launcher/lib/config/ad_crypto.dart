import 'dart:convert';

import 'package:cryptography/cryptography.dart';

/// AES-256-GCM envelope used by the v2 Firestore ad configuration.
///
/// The `ad_config/main_v2` document stores the whole config as a single
/// `enc_payload` string: `base64(nonce || ciphertext || tag)`. This class
/// derives the 256-bit key with PBKDF2-HMAC-SHA256 and decrypts that payload.
///
/// The passphrase ships inside the APK, so this protects the ad units and
/// placements from casual inspection of the public Firestore document — it is
/// not a real secret boundary against someone who can reverse the APK.
class AdCrypto {
  AdCrypto._();

  /// Identifier written to Firestore so a key rotation is visible.
  static const keyId = 'gta6-key-1';

  static const algorithmName = 'AES-256-GCM';

  /// PBKDF2 rounds; must match `tool/seed_firestore.py`.
  static const iterations = 120000;

  static const _passphrase = '9a7be298de8a116c6d395bb9851494198627a9b2350b2a65410132ed4cc939e9';
  static const _salt = 'd553e3a9ad7343c9f92f8596e4236a2e';
  static const _nonceLength = 12;
  static const _macLength = 16;

  static final AesGcm _aes = AesGcm.with256bits();
  static Future<SecretKey>? _keyFuture;

  static Future<SecretKey> _key() {
    return _keyFuture ??= Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    ).deriveKeyFromPassword(password: _passphrase, nonce: utf8.encode(_salt));
  }

  /// Decrypts `base64(nonce || ciphertext || tag)` into the config map.
  static Future<Map<String, dynamic>> decryptPayload(String payload) async {
    final bytes = base64Decode(payload.trim());
    if (bytes.length < _nonceLength + _macLength) {
      throw const FormatException('Encrypted ad payload is too short.');
    }
    final nonce = bytes.sublist(0, _nonceLength);
    final mac = bytes.sublist(bytes.length - _macLength);
    final cipherText = bytes.sublist(_nonceLength, bytes.length - _macLength);
    final clear = await _aes.decrypt(
      SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
      secretKey: await _key(),
    );
    final decoded = jsonDecode(utf8.decode(clear));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Encrypted ad payload is not a JSON map.');
    }
    return decoded;
  }
}
