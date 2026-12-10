import 'dart:convert';
import 'dart:io';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'protocol.dart';

/// An encrypted, versioned atomic snapshot. Keys are stored by Android Keystore.
class Repository {
  final Directory directory;
  final SecretKey key;
  Future<void> _tail = Future.value();
  Repository(this.directory, this.key);
  static Future<Repository> mobile(Directory dir) async {
    const storage = FlutterSecureStorage();
    var value = await storage.read(key: 'vault-v1');
    if (value == null) {
      value = base64Encode(
        await (await AesGcm.with256bits().newSecretKey()).extractBytes(),
      );
      await storage.write(key: 'vault-v1', value: value);
    }
    return Repository(dir, SecretKey(base64Decode(value)));
  }

  Future<Json> read() async {
    final file = File('${directory.path}/state.v1');
    if (!await file.exists()) return {};
    final box = SecretBox.fromConcatenation(
      await file.readAsBytes(),
      nonceLength: 12,
      macLength: 16,
    );
    final j = jsonDecode(
      utf8.decode(await AesGcm.with256bits().decrypt(box, secretKey: key)),
    );
    if (j['schema'] != 1) {
      throw const FormatException('Unsupported storage schema');
    }
    return Map<String, dynamic>.from(j['state']);
  }

  Future<void> write(Json state) {
    final bytes = utf8.encode(jsonEncode({'schema': 1, 'state': state}));
    final task = _tail.catchError((_) {}).then((_) async {
      await directory.create(recursive: true);
      final box = await AesGcm.with256bits().encrypt(bytes, secretKey: key);
      final temp = File('${directory.path}/state.tmp');
      await temp.writeAsBytes(box.concatenation(), flush: true);
      await temp.rename('${directory.path}/state.v1');
    });
    _tail = task;
    return task;
  }
}
