import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshchat/core/protocol.dart';
import 'package:meshchat/core/repository.dart';
import 'package:meshchat/core/mesh_service.dart';

Future<void> eventually(bool Function() condition) async {
  for (var i = 0; i < 150; i++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 40));
  }
  expect(condition(), isTrue, reason: 'Condition not reached in six seconds');
}

Future<MeshService> node() async {
  final dir = await Directory.systemTemp.createTemp('meshchat-test-');
  final s = MeshService(
    Repository(dir, await AesGcm.with256bits().newSecretKey()),
  );
  await s.init(nativeRadio: false);
  addTearDown(() async {
    await s.shutdown();
    await dir.delete(recursive: true);
  });
  return s;
}

Future<void> pair(MeshService a, MeshService b) async {
  final port = await a.lan.host(port: 0, discoverable: false);
  await b.lan.connect('127.0.0.1', port);
  await eventually(
    () =>
        a.peers.containsKey(b.identity.id) &&
        b.peers.containsKey(a.identity.id),
  );
  await a.trust(b.identity.id, true);
  await b.trust(a.identity.id, true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Signed envelopes reject tampering, version, expiry and invalid hops',
    () async {
      final id = await Identity.create('Alice');
      final p = await id.packet('text', '#LongFast', {'body': 'hello'});
      await validatePacket(p);
      await expectLater(
        validatePacket({
          ...p,
          'data': {'body': 'tampered'},
        }),
        throwsFormatException,
      );
      await expectLater(validatePacket({...p, 'v': 99}), throwsFormatException);
      await expectLater(
        validatePacket(p, time: p['expires'] + 1),
        throwsFormatException,
      );
      await expectLater(
        validatePacket({...p, 'hops': 8}),
        throwsFormatException,
      );
    },
  );
  test('AES-GCM roundtrip rejects changed ciphertext and context', () async {
    final a = await Identity.create('Alice');
    final b = await Identity.create('Bob');
    final d = await a.seal({'body': 'secret'}, b.exchangeKey, b.id, 'text');
    expect((await b.open(d, a.exchangeKey, a.id))['body'], 'secret');
    await expectLater(
      b.open({...d, 'context': 'offer'}, a.exchangeKey, a.id),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
    final corrupted = base64Decode(d['cipher']);
    corrupted[0] ^= 1;
    await expectLater(
      b.open({...d, 'cipher': base64Encode(corrupted)}, a.exchangeKey, a.id),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
  });
  test('Manifests reject traversal, oversize and inconsistent counts', () {
    final m = <String, dynamic>{
      'name': 'test.bin',
      'size': 1,
      'hash': digest([1]),
      'count': 1,
    };
    validateManifest(m);
    expect(
      () => validateManifest({...m, 'name': '../escape'}),
      throwsFormatException,
    );
    expect(
      () => validateManifest({...m, 'size': maxFile + 1}),
      throwsFormatException,
    );
    expect(
      () => validateManifest({...m, 'count': 500000}),
      throwsFormatException,
    );
  });
  test('Identity, history and queue survive encrypted restart', () async {
    final s = await node();
    await s.sendText('#LongFast', 'queued offline');
    final bytes = await File(
      '${s.repository.directory.path}/state.v1',
    ).readAsBytes();
    expect(
      utf8.decode(bytes, allowMalformed: true),
      isNot(contains('queued offline')),
    );
    final restored = MeshService(s.repository);
    await restored.init(nativeRadio: false);
    expect(restored.identity.id, s.identity.id);
    expect(restored.pending.length, 1);
    expect(restored.messages.single['body'], 'queued offline');
    await restored.shutdown();
  });
  test(
    'Offline private text requires destination ACK and suppresses duplicates',
    () async {
      final a = await node();
      final b = await node();
      await pair(a, b);
      await b.lan.stop();
      await eventually(() => !a.connected);
      await a.sendText(b.identity.id, 'offline secret');
      expect(a.messages.single['status'], 'Queued locally');
      final p = Map<String, dynamic>.from(a.pending.values.single);
      expect(jsonEncode(p), isNot(contains('offline secret')));
      await b.lan.connect('127.0.0.1', a.lan.server!.port);
      await a.tick();
      await eventually(
        () => a.messages.single['status'] == 'Destination received',
      );
      expect(b.messages.single['body'], 'offline secret');
      await b.process('test', p);
      expect(b.messages.length, 1);
      expect(a.pending, isEmpty);
    },
  );
  test('Unverified DM and invalid text never queue', () async {
    final s = await node();
    await expectLater(s.sendText('unknown', 'secret'), throwsFormatException);
    await expectLater(s.sendText('#LongFast', '   '), throwsFormatException);
    await expectLater(
      s.sendText('#LongFast', 'x' * 4097),
      throwsFormatException,
    );
    expect(s.pending, isEmpty);
  });
  test('Three socket nodes relay sealed text without exposing body', () async {
    final relay = await node();
    final a = await node();
    final b = await node();
    await pair(relay, a);
    await b.lan.connect('127.0.0.1', relay.lan.server!.port);
    await a.hello();
    await b.hello();
    await eventually(
      () =>
          a.peers.containsKey(b.identity.id) &&
          b.peers.containsKey(a.identity.id),
    );
    await a.trust(b.identity.id, true);
    await b.trust(a.identity.id, true);
    await a.sendText(b.identity.id, 'through relay');
    await eventually(
      () => a.messages.single['status'] == 'Destination received',
    );
    expect(b.messages.single['body'], 'through relay');
    expect(relay.messages, isEmpty);
  });
  test(
    'File consent rejects bytes; accepted encrypted binary verifies exactly',
    () async {
      final a = await node();
      final b = await node();
      await pair(a, b);
      final bytes = Uint8List.fromList(List.generate(150000, (i) => i % 251));
      await a.offerFile(b.identity.id, 'reject.bin', bytes);
      await eventually(() => b.transfers.isNotEmpty);
      final rejected = b.transfers.keys.single;
      expect(b.chunks, isEmpty);
      await b.approveFile(rejected, false);
      await eventually(() => a.transfers[rejected]!['status'] == 'Rejected');
      expect(b.chunks, isEmpty);
      await a.offerFile(b.identity.id, 'binary.bin', bytes);
      await eventually(() => b.transfers.length == 2);
      final id = b.transfers.keys.last;
      await b.approveFile(id, true);
      await eventually(() => b.transfers[id]!['status'] == 'Verified');
      await eventually(() => a.transfers[id]!['status'] == 'Verified');
      expect(await b.exportFile(id), bytes);
    },
  );
  test('Corrupted digest cannot become verified or exported', () async {
    final a = await node();
    final b = await node();
    await pair(a, b);
    final offer = await a.make('offer', b.identity.id, {
      'name': 'bad.bin',
      'size': 1,
      'count': 1,
      'hash': digest([1]),
    });
    await b.process('test', offer);
    await b.approveFile(offer['id'], true);
    final chunk = await a.make('chunk', b.identity.id, {
      'id': offer['id'],
      'index': 0,
      'bytes': base64Encode([2]),
    });
    await b.process('test', chunk);
    expect(b.transfers[offer['id']]!['status'], 'Failed · integrity mismatch');
    await expectLater(b.exportFile(offer['id']), throwsFormatException);
  });
}
