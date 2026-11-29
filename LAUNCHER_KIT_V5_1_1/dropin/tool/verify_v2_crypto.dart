// Verifies that the Dart AES-256-GCM envelope matches the Python seeder.
//
// Usage:
//   python3 -c "import sys,json; sys.path.insert(0,'tool'); \
//     import seed_firestore as sf; \
//     print(sf.encrypt_config(json.load(open('firestore/ad_config_v2.json')))['p'])" \
//     > /tmp/payload.txt
//   dart run tool/verify_v2_crypto.dart /tmp/payload.txt
import 'dart:io';

import 'package:video_downloader/config/ad_crypto.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln(
      'usage: dart run tool/verify_v2_crypto.dart <payload-file>',
    );
    exit(2);
  }
  final payload = File(args.first).readAsStringSync().trim();
  final envelope = await AdCrypto.decryptPayload(payload);

  // v2.1 nests the ad config under `config`; a bare config map still works.
  final nested = envelope['config'];
  final config = nested is Map ? Map<String, dynamic>.from(nested) : envelope;

  final placements = config['placements'];
  final units = config['ad_units'];
  final launchChain = config['aggressive_launch_chain'];
  final homeChain = config['aggressive_home_chain'];
  stdout.writeln(
    'decrypted ${config.length} fields, '
    '${placements is Map ? placements.length : 0} placements, '
    '${units is Map ? units.length : 0} ad units '
    '(key_id=${envelope['key_id'] ?? AdCrypto.keyId}, '
    '${envelope['enc_algo'] ?? AdCrypto.algorithmName})',
  );
  stdout.writeln('launch chain: ${launchChain ?? '(derived)'}');
  stdout.writeln('home chain:   ${homeChain ?? '(derived)'}');
}
