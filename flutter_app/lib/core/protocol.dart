import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';

typedef Json = Map<String, dynamic>;
const maxFrame = 140000;
const maxText = 4096;
const maxFile = 10 * 1024 * 1024;
const chunkSize = 65536;
const queueLimit = 500;
const channels = ['#LongFast', '#Emergency', '#FieldOps'];
String digest(List<int> bytes) => hash.sha256.convert(bytes).toString();
String canonical(dynamic value) {
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort();
    return '{${keys.map((k) => '${jsonEncode(k)}:${canonical(value[k])}').join(',')}}';
  }
  if (value is List) return '[${value.map(canonical).join(',')}]';
  return jsonEncode(value);
}

String randomId() =>
    base64UrlEncode(List.generate(24, (_) => Random.secure().nextInt(256)));

class Identity {
  final SimpleKeyPair signing;
  final SimpleKeyPair exchange;
  final String publicKey;
  final String exchangeKey;
  String name;
  String get id => digest(base64Decode(publicKey));
  Identity(
    this.signing,
    this.exchange,
    this.publicKey,
    this.exchangeKey,
    this.name,
  );
  static Future<Identity> create(String name) async {
    final s = await Ed25519().newKeyPair();
    final x = await X25519().newKeyPair();
    return Identity(
      s,
      x,
      base64Encode((await s.extractPublicKey()).bytes),
      base64Encode((await x.extractPublicKey()).bytes),
      name,
    );
  }

  static Future<Identity> restore(Json j) async {
    final s = await Ed25519().newKeyPairFromSeed(base64Decode(j['seed']));
    final x = await X25519().newKeyPairFromSeed(
      base64Decode(j['exchangeSeed']),
    );
    return Identity(
      s,
      x,
      base64Encode((await s.extractPublicKey()).bytes),
      base64Encode((await x.extractPublicKey()).bytes),
      j['name'],
    );
  }

  Future<Json> save() async => {
    'seed': base64Encode(await signing.extractPrivateKeyBytes()),
    'exchangeSeed': base64Encode(await exchange.extractPrivateKeyBytes()),
    'name': name,
  };
  Future<Json> packet(
    String type,
    String to,
    Json data, {
    int hops = 3,
    int? expires,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final p = <String, dynamic>{
      'v': 1,
      'id': randomId(),
      'type': type,
      'from': id,
      'name': name,
      'key': publicKey,
      'xkey': exchangeKey,
      'to': to,
      'created': now,
      'expires': expires ?? now + 86400000,
      'budget': hops,
      'data': data,
    };
    p['sig'] = base64Encode(
      (await Ed25519().sign(utf8.encode(canonical(p)), keyPair: signing)).bytes,
    );
    p['hops'] = hops;
    return p;
  }

  Future<SecretKey> shared(String key, String peerId) async {
    final secret = await X25519().sharedSecretKey(
      keyPair: exchange,
      remotePublicKey: SimplePublicKey(
        base64Decode(key),
        type: KeyPairType.x25519,
      ),
    );
    final ids = [id, peerId]..sort();
    return Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
      secretKey: secret,
      nonce: utf8.encode('MeshChat-v1'),
      info: utf8.encode(ids.join(':')),
    );
  }

  Future<Json> seal(
    Json data,
    String key,
    String peerId,
    String context,
  ) async {
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(jsonEncode(data)),
      secretKey: await shared(key, peerId),
      aad: utf8.encode('$id:$peerId:$context'),
    );
    return {
      'sealed': true,
      'nonce': base64Encode(box.nonce),
      'cipher': base64Encode(box.cipherText),
      'tag': base64Encode(box.mac.bytes),
      'context': context,
    };
  }

  Future<Json> open(Json data, String key, String peerId) async {
    final bytes = await AesGcm.with256bits().decrypt(
      SecretBox(
        base64Decode(data['cipher']),
        nonce: base64Decode(data['nonce']),
        mac: Mac(base64Decode(data['tag'])),
      ),
      secretKey: await shared(key, peerId),
      aad: utf8.encode('$peerId:$id:${data['context']}'),
    );
    return Map<String, dynamic>.from(jsonDecode(utf8.decode(bytes)));
  }
}

Future<void> validatePacket(Json p, {int? time}) async {
  final now = time ?? DateTime.now().millisecondsSinceEpoch;
  if (utf8.encode(jsonEncode(p)).length > maxFrame || p['v'] != 1) {
    throw const FormatException('Unsupported or oversized frame');
  }
  for (final k in ['id', 'from', 'to', 'name', 'key', 'xkey', 'type', 'sig']) {
    if (p[k] is! String ||
        (p[k] as String).isEmpty ||
        (p[k] as String).length > 256) {
      throw const FormatException('Invalid envelope');
    }
  }
  if (!RegExp(r'^[A-Za-z0-9_-]{32}$').hasMatch(p['id'])) {
    throw const FormatException('Invalid packet identifier');
  }
  if (p['to'] != '*' &&
      !channels.contains(p['to']) &&
      !RegExp(r'^[a-f0-9]{64}$').hasMatch(p['to'])) {
    throw const FormatException('Invalid destination');
  }
  if (p['to'] == '*' && p['type'] != 'hello') {
    throw const FormatException('Invalid broadcast type');
  }
  if (![
        'hello',
        'text',
        'ack',
        'relayAccepted',
        'offer',
        'accept',
        'reject',
        'chunk',
        'cancel',
        'fileDone',
      ].contains(p['type']) ||
      p['data'] is! Map) {
    throw const FormatException('Invalid event');
  }
  if (p['created'] is! int ||
      p['expires'] is! int ||
      p['expires'] <= now ||
      p['created'] > now + 60000 ||
      p['expires'] - p['created'] > 86400000 ||
      p['expires'] <= p['created']) {
    throw const FormatException('Expired or invalid lifetime');
  }
  if (p['hops'] is! int ||
      p['budget'] is! int ||
      p['hops'] < 0 ||
      p['hops'] > p['budget'] ||
      p['budget'] < 1 ||
      p['budget'] > 7) {
    throw const FormatException('Invalid hop limit');
  }
  final key = base64Decode(p['key']);
  if (key.length != 32 ||
      base64Decode(p['xkey']).length != 32 ||
      digest(key) != p['from']) {
    throw const FormatException('Invalid identity');
  }
  final signed = Map<String, dynamic>.from(p)
    ..remove('sig')
    ..remove('hops');
  if (!await Ed25519().verify(
    utf8.encode(canonical(signed)),
    signature: Signature(
      base64Decode(p['sig']),
      publicKey: SimplePublicKey(key, type: KeyPairType.ed25519),
    ),
  )) {
    throw const FormatException('Invalid signature');
  }
}

void validateManifest(Json m) {
  if (m['kind'] == 'voice' &&
      (m['durationMs'] is! int ||
          m['durationMs'] < 1 ||
          m['durationMs'] > 60000 ||
          !(m['name'] is String && (m['name'] as String).endsWith('.m4a')))) {
    throw const FormatException('Invalid voice message (limit 60 seconds)');
  }
  if (m['name'] is! String ||
      (m['name'] as String).isEmpty ||
      (m['name'] as String).length > 160 ||
      RegExp(r'[/\\\x00-\x1f]').hasMatch(m['name']) ||
      m['name'] == '.' ||
      m['name'] == '..') {
    throw const FormatException('Unsafe file name');
  }
  if (m['size'] is! int ||
      m['size'] < 0 ||
      m['size'] > maxFile ||
      m['count'] != (m['size'] / chunkSize).ceil() ||
      m['hash'] is! String ||
      !RegExp(r'^[a-f0-9]{64}$').hasMatch(m['hash'])) {
    throw const FormatException('Invalid file manifest (limit 10 MiB)');
  }
}
