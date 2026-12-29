import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'protocol.dart';
import 'repository.dart';
import '../transport/lan.dart';
import '../transport/radio.dart';

class MeshService extends ChangeNotifier {
  final Repository repository;
  late Identity identity;
  late final LanTransport lan;
  RadioTransport? radio;
  final List<Json> messages = [];
  final Map<String, Json> peers = {};
  final Map<String, Json> pending = {};
  final Map<String, Json> retries = {};
  final Map<String, int> seen = {};
  final Map<String, Json> transfers = {};
  final Map<String, Uint8List> outgoingFiles = {};
  final Map<String, Map<int, Uint8List>> chunks = {};
  final List<Json> radioDevices = [];
  final List<String> diagnostics = [];
  final Map<String, Completer<void>> chunkAcks = {};
  Timer? timer;
  String? error;
  bool ready = false, relayEnabled = false, secureDm = true;
  bool identitySet = false;
  int hopLimit = 3;
  int peerTimeout = 45;
  Future<void> _incoming = Future.value();
  int _inflightFrames = 0;
  Future<void> _persistence = Future.value();
  MeshService(this.repository) {
    lan = LanTransport(receive, linksChanged, fail);
  }
  bool get connected =>
      lan.links.isNotEmpty || (radio?.links.isNotEmpty ?? false);
  bool get hosting => lan.hosting;
  String get status => lan.connecting
      ? 'Connecting'
      : hosting
      ? 'Hosting local relay'
      : connected
      ? 'Connected'
      : 'Offline · messages queue locally';
  void fail(String message) {
    error = message;
    log(message);
    notifyListeners();
  }

  void log(String text) {
    diagnostics.insert(
      0,
      '${DateTime.now().toIso8601String().substring(11, 19)} $text',
    );
    if (diagnostics.length > 100) diagnostics.removeLast();
  }

  Future<void> init({bool nativeRadio = true}) async {
    final state = await repository.read();
    identity = state['identity'] == null
        ? await Identity.create('Explorer')
        : await Identity.restore(Map<String, dynamic>.from(state['identity']));
    for (final p in (state['peers'] as List? ?? [])) {
      peers[p['id']] = Map<String, dynamic>.from(p)..['online'] = false;
    }
    messages.addAll(
      (state['messages'] as List? ?? []).map(
        (e) => Map<String, dynamic>.from(e),
      ),
    );
    for (final p in (state['pending'] as List? ?? [])) {
      pending[p['id']] = Map<String, dynamic>.from(p);
    }
    seen.addAll(Map<String, int>.from(state['seen'] ?? {}));
    for (final entry in (state['retries'] as Map? ?? {}).entries) {
      retries[entry.key] = Map<String, dynamic>.from(entry.value);
    }
    relayEnabled = state['relay'] ?? false;
    secureDm = state['secure'] ?? true;
    identitySet = state['identitySet'] ?? false;
    hopLimit = (state['hops'] as int? ?? 3).clamp(1, 7);
    peerTimeout = (state['peerTimeout'] as int? ?? 45).clamp(15, 120);
    // Partial data is never presented as a completed transfer after process death.
    for (final t in (state['transfers'] as List? ?? [])) {
      final item = Map<String, dynamic>.from(t);
      if (![
        'Verified',
        'Rejected',
        'Cancelled',
        'Failed',
      ].contains(item['status'])) {
        item['status'] = 'Interrupted · restart transfer';
      }
      transfers[item['id']] = item;
    }
    final temp = Directory('${repository.directory.path}/partial');
    if (await temp.exists()) await temp.delete(recursive: true);
    ready = true;
    await persist();
    if (nativeRadio) {
      radio = RadioTransport(receive, onRadio);
      radio!.start();
    }
    timer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(tick()),
    );
    notifyListeners();
  }

  Future<void> persist() {
    final task = _persistence.catchError((_) {}).then((_) async {
      await repository.write({
        'identity': await identity.save(),
        'identitySet': identitySet,
        'peers': peers.values.toList(),
        'messages': messages,
        'pending': pending.values.toList(),
        'retries': retries,
        'seen': seen,
        'relay': relayEnabled,
        'secure': secureDm,
        'hops': hopLimit,
        'peerTimeout': peerTimeout,
        'transfers': transfers.values.toList(),
      });
    });
    _persistence = task;
    return task;
  }

  Future<void> settings({
    String? name,
    int? hops,
    bool? secure,
    bool? relay,
    int? staleTimeout,
  }) async {
    if (name != null) {
      if (name.trim().isEmpty || name.trim().length > 32) {
        throw const FormatException(
          'Display name must contain 1–32 characters',
        );
      }
      identity.name = name.trim();
      identitySet = true;
    }
    hopLimit = (hops ?? hopLimit).clamp(1, 7);
    peerTimeout = (staleTimeout ?? peerTimeout).clamp(15, 120);
    secureDm = secure ?? secureDm;
    relayEnabled = relay ?? relayEnabled;
    await persist();
    await hello();
    notifyListeners();
  }

  void linksChanged() {
    if (ready) {
      if (!connected) {
        for (final p in peers.values) {
          p['online'] = false;
        }
        for (final t in transfers.values) {
          if ([
            'Sending',
            'Receiving',
            'Awaiting approval',
            'Awaiting verification',
          ].contains(t['status'])) {
            t['status'] = 'Interrupted · restart transfer';
            chunks.remove(t['id']);
            outgoingFiles.remove(t['id']);
          }
        }
      }
      unawaited(hello().catchError((_) => fail('Unable to announce identity')));
      notifyListeners();
    }
  }

  Future<void> hello() async {
    if (!ready) return;
    await broadcast(
      await identity.packet('hello', '*', {
        'relay': relayEnabled,
      }, expires: DateTime.now().millisecondsSinceEpoch + 30000),
    );
  }

  Future<void> broadcast(Json p, {String? except}) async {
    lan.send(p, except: except);
    try {
      await radio?.send(p, except: except);
    } catch (_) {
      fail('Bluetooth link interrupted');
    }
  }

  void receive(String link, Json packet) {
    if (_inflightFrames >= 64) {
      log('Inbound capacity reached; frame rejected');
      return;
    }
    _inflightFrames++;
    _incoming = _incoming
        .then((_) => process(link, packet))
        .catchError((_) {
          fail('Rejected invalid, untrusted, or tampered packet');
        })
        .whenComplete(() {
          _inflightFrames--;
        });
  }

  Future<void> drain() => _incoming;
  Future<void> process(String link, Json p) async {
    await validatePacket(p);
    if (p['from'] == identity.id) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final peer = peers[p['from']];
    // Exchange-key changes invalidate previously granted trust.
    if (peer != null && peer['xkey'] != p['xkey']) peer['trusted'] = false;
    final incomingHops = (p['budget'] as int) - (p['hops'] as int);
    peers[p['from']] = {
      'id': p['from'],
      'name': p['name'],
      'key': p['key'],
      'xkey': p['xkey'],
      'trusted': peer?['trusted'] ?? false,
      'blocked': peer?['blocked'] ?? false,
      'online': true,
      'seen': now,
      'method': link.startsWith('bt:') ? 'Bluetooth' : 'Local Wi-Fi',
      'hops': incomingHops,
    };
    if (peers[p['from']]!['blocked'] == true) return;
    if (peers.length > 200) {
      final oldest = peers.keys.firstWhere(
        (id) => peers[id]!['trusted'] != true,
        orElse: () => p['from'],
      );
      peers.remove(oldest);
    }
    if (p['type'] == 'hello') {
      if (seen.containsKey(p['id'])) return;
      seen[p['id']] = p['expires'];
      if (peer == null || peer['online'] != true) await hello();
      await forward(link, p);
      notifyListeners();
      return;
    }
    if (seen.containsKey(p['id'])) {
      if (p['to'] == identity.id && p['type'] == 'text') await receipt(p);
      return;
    }
    final addressed = p['to'] == identity.id || channels.contains(p['to']);
    if (!addressed) {
      if (link.startsWith('bt:') && peers[p['from']]?['trusted'] != true) {
        return;
      }
      if (p['type'] == 'ack') {
        final original = pending[p['data']['id']];
        if (original != null &&
            original['to'] == p['from'] &&
            original['from'] == p['to']) {
          pending.remove(original['id']);
        }
      }
      if ((hosting || relayEnabled) &&
          (p['type'] == 'text' || p['type'] == 'ack')) {
        if (pending.length >= queueLimit) {
          log('Relay queue full');
          return;
        }
        pending[p['id']] = p;
        if (p['type'] == 'text') {
          await persist();
          await broadcast(
            await identity.packet('relayAccepted', p['from'], {'id': p['id']}),
          );
        }
      }
      seen[p['id']] = p['expires'];
      await forward(link, p);
      await persist();
      return;
    }
    Json data = Map<String, dynamic>.from(p['data']);
    if (data['sealed'] == true) {
      if (peers[p['from']]?['trusted'] != true ||
          data['context'] != p['type']) {
        throw const FormatException('Verify sender identity first');
      }
      data = await identity.open(data, p['xkey'], p['from']);
    } else if (p['to'] == identity.id &&
        secureDm &&
        !['ack', 'relayAccepted', 'cancel', 'reject'].contains(p['type'])) {
      throw const FormatException(
        'Plaintext direct payload rejected in private mode',
      );
    }
    switch (p['type']) {
      case 'text':
        if (data['body'] is! String ||
            (data['body'] as String).trim().isEmpty ||
            utf8.encode(data['body']).length > maxText) {
          throw const FormatException('Invalid text');
        }
        messages.add({
          'id': p['id'],
          'from': p['from'],
          'name': p['name'],
          'to': p['to'],
          'body': data['body'],
          'time': p['created'],
          'expires': p['expires'],
          'status': 'Received',
          'secure': p['data']['sealed'] == true,
        });
        trimHistory();
        seen[p['id']] = p['expires'];
        await persist();
        if (p['to'] == identity.id) await receipt(p);
      case 'relayAccepted':
        if (pending[data['id']]?['from'] == identity.id) {
          for (final m in messages) {
            if (m['id'] == data['id'] &&
                m['status'] != 'Destination received') {
              m['status'] = 'Relay accepted · awaiting destination';
            }
          }
        }
      case 'ack':
        final original = pending[data['id']];
        if (original != null &&
            original['from'] == identity.id &&
            original['to'] == p['from']) {
          pending.remove(data['id']);
          for (final m in messages) {
            if (m['id'] == data['id']) m['status'] = 'Destination received';
          }
        }
        final key = '${p['from']}:${data['chunk']}';
        chunkAcks.remove(key)?.complete();
      case 'offer':
        validateManifest(data);
        final storedSize = transfers.values
            .where(
              (t) =>
                  t['incoming'] == true &&
                  !['Rejected', 'Cancelled', 'Failed'].contains(t['status']),
            )
            .fold<int>(0, (n, t) => n + (t['size'] as int));
        if (storedSize + (data['size'] as int) > 50 * 1024 * 1024) {
          throw const FormatException(
            'Received-file quota full. Clear local files.',
          );
        }
        final active = transfers.values
            .where(
              (t) =>
                  ['Awaiting your approval', 'Receiving'].contains(t['status']),
            )
            .length;
        if (active >= 3 || transfers.length >= 100) {
          throw const FormatException('Transfer capacity reached');
        }
        transfers[p['id']] = {
          ...data,
          'id': p['id'],
          'peer': p['from'],
          'sender': p['name'],
          'time': p['created'],
          'incoming': true,
          'secure': p['data']['sealed'] == true,
          'status': 'Awaiting your approval',
          'progress': 0.0,
          'expires': p['expires'],
        };
      case 'accept':
        final t = transfers[data['id']];
        if (t != null &&
            t['peer'] == p['from'] &&
            t['status'] == 'Awaiting approval') {
          unawaited(sendChunks(t));
        }
      case 'reject':
      case 'cancel':
        final t = transfers[data['id']];
        if (t != null && t['peer'] == p['from'] && t['status'] != 'Verified') {
          t['status'] = p['type'] == 'reject' ? 'Rejected' : 'Cancelled';
          chunks.remove(t['id']);
          outgoingFiles.remove(t['id']);
        }
      case 'chunk':
        await receiveChunk(p, data);
      case 'fileDone':
        final t = transfers[data['id']];
        if (t != null &&
            t['peer'] == p['from'] &&
            t['incoming'] == true &&
            t['status'] == 'Verified' &&
            data['request'] == true) {
          await broadcast(
            await make('fileDone', t['peer'], {
              'id': t['id'],
              'hash': t['hash'],
            }, encrypted: t['secure']),
          );
        }
        if (t != null &&
            t['peer'] == p['from'] &&
            !t['incoming'] &&
            data['hash'] == t['hash'] &&
            t['status'] == 'Awaiting verification') {
          t['status'] = 'Verified';
          t['progress'] = 1.0;
          outgoingFiles.remove(t['id']);
        }
    }
    seen[p['id']] = p['expires'];
    if (channels.contains(p['to'])) await forward(link, p);
    await persist();
    notifyListeners();
  }

  Future<void> forward(String link, Json p) async {
    if (!(hosting || relayEnabled) || p['hops'] <= 0) return;
    if (link.startsWith('bt:') && peers[p['from']]?['trusted'] != true) {
      return;
    }
    await broadcast({...p, 'hops': p['hops'] - 1}, except: link);
  }

  Future<void> receipt(Json p) async =>
      broadcast(await identity.packet('ack', p['from'], {'id': p['id']}));
  Future<Json> make(
    String type,
    String to,
    Json data, {
    bool? encrypted,
  }) async {
    if (encrypted ?? (secureDm && !channels.contains(to))) {
      final peer = peers[to];
      if (peer == null || peer['trusted'] != true || peer['blocked'] == true) {
        throw const FormatException(
          'Compare fingerprints and approve this contact on both devices first',
        );
      }
      data = await identity.seal(data, peer['xkey'], to, type);
    }
    return identity.packet(type, to, data, hops: hopLimit);
  }

  Future<void> sendText(String to, String text) async {
    if (text.trim().isEmpty || utf8.encode(text).length > maxText) {
      throw const FormatException('Message must contain 1–4096 UTF-8 bytes');
    }
    if (pending.length >= queueLimit) {
      throw const FormatException(
        'Queue full. Clear queued messages or wait for delivery.',
      );
    }
    final p = await make('text', to, {'body': text.trim()});
    pending[p['id']] = p;
    messages.add({
      'id': p['id'],
      'from': identity.id,
      'name': identity.name,
      'to': to,
      'body': text.trim(),
      'time': p['created'],
      'expires': p['expires'],
      'status': connected
          ? (channels.contains(to)
                ? 'Broadcast · receipt unconfirmed'
                : 'Sent · awaiting destination')
          : 'Queued locally',
      'secure': p['data']['sealed'] == true,
    });
    trimHistory();
    await persist();
    await broadcast(p);
    notifyListeners();
  }

  void trimHistory() {
    while (messages.length > 1000) {
      messages.removeAt(0);
    }
  }

  Future<void> trust(String id, bool trusted, {bool block = false}) async {
    final p = peers[id];
    if (p == null) return;
    p['trusted'] = trusted;
    p['blocked'] = block;
    if (block || !trusted) {
      pending.removeWhere(
        (_, packet) => packet['to'] == id || packet['from'] == id,
      );
      for (final m in messages) {
        if (m['to'] == id && m['status'] != 'Destination received') {
          m['status'] = block
              ? 'Cancelled · contact blocked'
              : 'Cancelled · contact no longer verified';
        }
      }
    }
    await persist();
    notifyListeners();
  }

  Future<void> tick() async {
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      seen.removeWhere((_, expiry) => expiry <= now);
      while (seen.length > 5000) {
        seen.remove(seen.keys.first);
      }
      for (final peer in peers.values) {
        if (now - (peer['seen'] as int) > peerTimeout * 1000) {
          peer['online'] = false;
        }
      }
      for (final p in pending.values.toList()) {
        if (p['expires'] <= now) {
          pending.remove(p['id']);
          for (final m in messages) {
            if (m['id'] == p['id']) m['status'] = 'Expired';
          }
        } else if (connected) {
          final retry = retries.putIfAbsent(
            p['id'],
            () => {'attempt': 0, 'next': 0},
          );
          if (now < retry['next']) continue;
          if (retry['attempt'] >= 600) {
            pending.remove(p['id']);
            for (final m in messages) {
              if (m['id'] == p['id']) {
                m['status'] = 'Failed · retry limit reached';
              }
            }
            continue;
          }
          final attempt = (retry['attempt'] as int) + 1;
          retry['attempt'] = attempt;
          retry['next'] =
              now + (5000 * (1 << attempt.clamp(0, 4))).clamp(5000, 60000);
          if (p['from'] == identity.id) {
            await broadcast(p);
          } else if ((hosting || relayEnabled) && p['hops'] > 0) {
            await broadcast({...p, 'hops': p['hops'] - 1});
            if (p['type'] == 'ack' && peers[p['to']]?['online'] == true) {
              pending.remove(p['id']);
            }
          }
          if (channels.contains(p['to'])) {
            pending.remove(p['id']);
            for (final message in messages) {
              if (message['id'] == p['id']) {
                message['status'] = 'Broadcast · receipt unconfirmed';
              }
            }
          }
        }
      }
      retries.removeWhere((id, _) => !pending.containsKey(id));
      for (final t in transfers.values) {
        if (t['expires'] != null &&
            t['expires'] <= now &&
            ![
              'Verified',
              'Cancelled',
              'Rejected',
              'Failed',
            ].contains(t['status'])) {
          t['status'] = 'Expired';
          chunks.remove(t['id']);
          outgoingFiles.remove(t['id']);
        }
      }
      if (connected) await hello();
      await persist();
      notifyListeners();
    } catch (_) {
      fail('Storage or connection unavailable. Free storage and retry.');
    }
  }

  Future<void> offerFile(
    String to,
    String name,
    Uint8List bytes, {
    int? voiceDurationMs,
  }) async {
    if (!connected || channels.contains(to)) {
      throw const FormatException('Files require a connected direct recipient');
    }
    if (outgoingFiles.length >= 2) {
      throw const FormatException('Only two outgoing files at a time');
    }
    final data = {
      if (voiceDurationMs != null) ...{
        'kind': 'voice',
        'durationMs': voiceDurationMs,
      },
      'name': name,
      'size': bytes.length,
      'hash': digest(bytes),
      'count': (bytes.length / chunkSize).ceil(),
    };
    validateManifest(data);
    final p = await make('offer', to, data);
    outgoingFiles[p['id']] = bytes;
    transfers[p['id']] = {
      ...data,
      'id': p['id'],
      'peer': to,
      'time': p['created'],
      'incoming': false,
      'secure': secureDm,
      'status': 'Awaiting approval',
      'progress': 0.0,
      'expires': p['expires'],
    };
    if (voiceDurationMs != null) {
      // Preserve the sender's note for playback after delivery or process death.
      await storeAttachment(transfers[p['id']]!, bytes);
    }
    await persist();
    await broadcast(p);
    notifyListeners();
  }

  Future<void> approveFile(String id, bool accept) async {
    final t = transfers[id]!;
    if (t['status'] != 'Awaiting your approval') return;
    t['status'] = accept ? 'Receiving' : 'Rejected';
    if (accept) chunks[id] = {};
    await persist();
    await broadcast(
      await make(accept ? 'accept' : 'reject', t['peer'], {
        'id': id,
      }, encrypted: t['secure']),
    );
    if (accept && t['size'] == 0) await finishFile(t);
    notifyListeners();
  }

  Future<void> cancelFile(String id) async {
    final t = transfers[id]!;
    t['status'] = 'Cancelled';
    chunks.remove(id);
    outgoingFiles.remove(id);
    await persist();
    await broadcast(await identity.packet('cancel', t['peer'], {'id': id}));
    notifyListeners();
  }

  Future<void> sendChunks(Json t) async {
    t['status'] = 'Sending';
    notifyListeners();
    try {
      final bytes = outgoingFiles[t['id']];
      if (bytes == null) {
        throw const FormatException('Reselect file after restart');
      }
      for (var i = 0; i < t['count']; i++) {
        if (t['status'] != 'Sending') return;
        final end = ((i + 1) * chunkSize).clamp(0, bytes.length);
        final p = await make('chunk', t['peer'], {
          'id': t['id'],
          'index': i,
          'bytes': base64Encode(bytes.sublist(i * chunkSize, end)),
        }, encrypted: t['secure']);
        final c = Completer<void>();
        chunkAcks['${t['peer']}:${p['id']}'] = c;
        await broadcast(p);
        await c.future.timeout(const Duration(seconds: 20));
        t['progress'] = (i + 1) / (t['count'] as int);
        notifyListeners();
      }
      t['status'] = 'Awaiting verification';
      // Receiver may finish before final chunk ACK is processed.
      await broadcast(
        await make('fileDone', t['peer'], {
          'id': t['id'],
          'request': true,
        }, encrypted: t['secure']),
      );
    } catch (_) {
      if (t['status'] != 'Cancelled') {
        t['status'] = 'Interrupted · restart transfer';
      }
      outgoingFiles.remove(t['id']);
      chunkAcks.removeWhere((key, _) => key.startsWith('${t['peer']}:'));
    }
    await persist();
    notifyListeners();
  }

  Future<void> receiveChunk(Json p, Json data) async {
    final t = transfers[data['id']];
    if (t == null ||
        t['peer'] != p['from'] ||
        t['status'] != 'Receiving' ||
        chunks[t['id']] == null) {
      throw const FormatException('File payload requires approval');
    }
    final i = data['index'];
    if (i is! int ||
        i < 0 ||
        i >= t['count'] ||
        data['bytes'] is! String ||
        (data['bytes'] as String).length > 87384) {
      throw const FormatException('Invalid chunk');
    }
    final bytes = base64Decode(data['bytes']);
    final expected = i == t['count'] - 1
        ? t['size'] - i * chunkSize
        : chunkSize;
    if (bytes.length != expected) {
      t['status'] = 'Failed';
      chunks.remove(t['id']);
      throw const FormatException('Chunk size mismatch');
    }
    chunks[t['id']]![i] = bytes;
    t['progress'] = chunks[t['id']]!.length / t['count'];
    await broadcast(
      await identity.packet('ack', p['from'], {'chunk': p['id']}),
    );
    if (chunks[t['id']]!.length == t['count']) await finishFile(t);
  }

  Future<void> finishFile(Json t) async {
    final builder = BytesBuilder(copy: false);
    for (var i = 0; i < t['count']; i++) {
      builder.add(chunks[t['id']]![i]!);
    }
    final bytes = builder.takeBytes();
    chunks.remove(t['id']);
    if (bytes.length != t['size'] || digest(bytes) != t['hash']) {
      t['status'] = 'Failed · integrity mismatch';
      await broadcast(
        await identity.packet('cancel', t['peer'], {'id': t['id']}),
      );
      return;
    }
    await storeAttachment(t, bytes);
    t['status'] = 'Verified';
    t['progress'] = 1.0;
    await broadcast(
      await make('fileDone', t['peer'], {
        'id': t['id'],
        'hash': t['hash'],
      }, encrypted: t['secure']),
    );
  }

  Future<void> storeAttachment(Json t, Uint8List bytes) async {
    // Store attachments encrypted; playback uses disposable private cache.
    final file = File('${repository.directory.path}/${t['id']}.verified');
    final encrypted = await identity.seal(
      {'bytes': base64Encode(bytes)},
      identity.exchangeKey,
      identity.id,
      'stored-file',
    );
    await file.writeAsString(jsonEncode(encrypted), flush: true);
    t['path'] = file.path;
  }

  Future<Uint8List> exportFile(String id) async {
    final t = transfers[id]!;
    final ownVoice = t['incoming'] == false && t['kind'] == 'voice';
    if ((!ownVoice && t['status'] != 'Verified') || t['path'] == null) {
      throw const FormatException(
        'Only verified received files can be exported',
      );
    }
    final data = await identity.open(
      Map<String, dynamic>.from(
        jsonDecode(await File(t['path']).readAsString()),
      ),
      identity.exchangeKey,
      identity.id,
    );
    final bytes = base64Decode(data['bytes']);
    if (bytes.length != t['size'] || digest(bytes) != t['hash']) {
      throw const FormatException('Stored file failed verification');
    }
    return bytes;
  }

  Future<void> clearHistory() async {
    for (final t in transfers.values) {
      if (t['status'] != 'Verified') t['status'] = 'Cancelled';
    }
    messages.clear();
    pending.clear();
    retries.clear();
    chunks.clear();
    outgoingFiles.clear();
    for (final t in transfers.values) {
      if (t['path'] != null) {
        final f = File(t['path']);
        if (await f.exists()) await f.delete();
      }
    }
    transfers.clear();
    await persist();
    notifyListeners();
  }

  void onRadio(Json e) {
    if (e['type'] == 'bleState') error = e['message'];
    if (e['type'] == 'error') fail(e['message'] ?? 'Radio error');
    if (e['type'] == 'device') {
      radioDevices.removeWhere(
        (d) => d['address'] == e['address'] && d['mode'] == e['mode'],
      );
      radioDevices.add(e);
    }
    if (e['type'] == 'btConnected' || e['type'] == 'btDisconnected') {
      linksChanged();
    }
    if (e['type'] == 'p2pReady') {
      unawaited(
        (() async {
          try {
            if (e['owner'] == true) {
              await lan.host();
            } else {
              await lan.connect(e['address'], 3000);
            }
          } catch (_) {
            fail(
              'Wi-Fi Direct group ready. Start relay on group owner, then connect using its address.',
            );
          }
        })(),
      );
    }
    notifyListeners();
  }

  Future<void> shutdown() async {
    timer?.cancel();
    await lan.stop();
    await persist();
  }

  @override
  void dispose() {
    timer?.cancel();
    unawaited(lan.stop());
    unawaited(radio?.close() ?? Future.value());
    super.dispose();
  }
}
