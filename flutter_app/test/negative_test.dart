import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshchat/core/protocol.dart';
import 'core_test.dart' show node, pair, eventually;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'LAN hosting does not bypass approval for Bluetooth relay origins',
    () async {
      final relay = await node();
      await relay.lan.host(port: 0, discoverable: false);
      final origin = await Identity.create('Unapproved Bluetooth origin');
      final destination = await Identity.create('Destination');
      final first = await origin.packet('text', destination.id, {
        'body': 'relay test',
      });
      await relay.process('bt:test', first);
      expect(relay.pending, isEmpty);
      await relay.trust(origin.id, true);
      final approved = await origin.packet('text', destination.id, {
        'body': 'approved relay test',
      });
      await relay.process('bt:test', approved);
      expect(relay.pending.containsKey(approved['id']), isTrue);
      await relay.trust(origin.id, false);
      expect(relay.pending, isEmpty);
    },
  );
  test('Forged destination receipt cannot confirm an offline packet', () async {
    final a = await node();
    final b = await node();
    final attacker = await node();
    await pair(a, b);
    await b.lan.stop();
    await a.sendText(b.identity.id, 'await receipt');
    final id = a.pending.keys.single;
    await a.process(
      'test',
      await attacker.identity.packet('ack', a.identity.id, {'id': id}),
    );
    expect(a.pending.containsKey(id), isTrue);
    expect(a.messages.single['status'], isNot('Destination received'));
  });
  test(
    'Expired queues are pruned and full queue rejects a new message',
    () async {
      final a = await node();
      final expired = await a.identity.packet('text', '#LongFast', {
        'body': 'expired',
      }, expires: DateTime.now().millisecondsSinceEpoch - 1);
      a.pending[expired['id']] = expired;
      await a.tick();
      expect(a.pending, isEmpty);
      for (var i = 0; i < queueLimit; i++) {
        a.pending['test-$i'] = expired;
      }
      await expectLater(
        a.sendText('#LongFast', 'must not enqueue'),
        throwsFormatException,
      );
      expect(a.pending.length, queueLimit);
    },
  );
  test('Public channel stays readable and is delivered once', () async {
    final a = await node();
    final b = await node();
    await pair(a, b);
    await a.sendText('#FieldOps', 'channel check');
    await eventually(() => b.messages.isNotEmpty);
    expect(b.messages.single['body'], 'channel check');
    expect(b.messages.single['secure'], isFalse);
    final p = a.pending.values.single;
    await b.process('test', p);
    expect(b.messages.length, 1);
    await a.tick();
    await b.lan.stop();
    await eventually(() => !a.connected);
    await a.sendText('#FieldOps', 'offline channel check');
    expect(a.messages.last['status'], 'Queued locally');
    await b.lan.connect('127.0.0.1', a.lan.server!.port);
    await a.tick();
    await eventually(() => b.messages.length == 2);
    expect(a.messages.last['status'], 'Broadcast · receipt unconfirmed');
    expect(a.pending, isEmpty);
  });
  test('Signed malicious IDs cannot reach file storage', () async {
    final a = await Identity.create('test');
    final p = await a.packet('offer', '#LongFast', {});
    p['id'] = '../../escaped';
    await expectLater(validatePacket(p), throwsFormatException);
  });
  test('Maximum private chunk fits the bounded wire frame', () async {
    final a = await Identity.create('a');
    final b = await Identity.create('b');
    final payload = await a.seal(
      {
        'bytes': base64Encode(List.filled(chunkSize, 42)),
        'id': randomId(),
        'index': 0,
      },
      b.exchangeKey,
      b.id,
      'chunk',
    );
    final p = await a.packet('chunk', b.id, payload);
    expect(utf8.encode(jsonEncode(p)).length, lessThan(maxFrame));
    await validatePacket(p);
  });
}
