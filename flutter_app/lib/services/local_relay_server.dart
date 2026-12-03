import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import '../models/mesh_models.dart';

class _FileRouteMeta {
  final String senderId;
  final String? targetId;
  const _FileRouteMeta(this.senderId, this.targetId);
}

class LocalRelayServer {
  static const int defaultPort = 3000;
  static const int discoveryPort = 45454;

  HttpServer? _httpServer;
  RawDatagramSocket? _udpSocket;
  String _hostName = 'MeshChat Device';
  final Map<WebSocket, String> _sockets = {};
  final Map<String, Map<String, dynamic>> _peers = {};
  final List<Map<String, dynamic>> _messages = [];
  final Map<String, List<Map<String, dynamic>>> _storeAndForward = {};
  final Map<String, _FileRouteMeta> _fileRoutes = {};
  final Random _rng = Random();

  bool get isRunning => _httpServer != null;
  int get connectedClientCount => _sockets.length;
  String get hostName => _hostName;

  void updateHostName(String name) {
    final clean = name.trim();
    if (clean.isNotEmpty) {
      _hostName = clean;
    }
  }

  Future<List<String>> start({
    int port = defaultPort,
    String hostName = 'MeshChat Device',
  }) async {
    updateHostName(hostName);
    if (_httpServer != null) {
      return getLocalIpAddresses();
    }

    _httpServer = await HttpServer.bind(InternetAddress.anyIPv4, port, shared: true);
    _httpServer!.listen((HttpRequest req) async {
      if (req.uri.path == '/ws' && WebSocketTransformer.isUpgradeRequest(req)) {
        final ws = await WebSocketTransformer.upgrade(req);
        _handleClient(ws);
      } else if (req.uri.path == '/api/health') {
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'status': 'ok',
          'hostName': _hostName,
          'peers': _peers.length,
        }));
        await req.response.close();
      } else {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      }
    });

    try {
      _udpSocket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
      _udpSocket!.broadcastEnabled = true;
      _udpSocket!.listen((RawSocketEvent event) {
        if (event != RawSocketEvent.read) return;
        final dg = _udpSocket?.receive();
        if (dg == null) return;
        final payload = utf8.decode(dg.data, allowMalformed: true).trim();
        if (payload == 'MESHCHAT_DISCOVER') {
          final safeName = _hostName.replaceAll('|', ' ').replaceAll('\n', ' ');
          final reply = utf8.encode('MESHCHAT_RELAY:$port|$safeName');
          _udpSocket?.send(reply, dg.address, dg.port);
        }
      });
    } catch (_) {
      // UDP beacon is best-effort
    }

    return getLocalIpAddresses();
  }

  Future<void> stop() async {
    for (final ws in _sockets.keys.toList()) {
      await ws.close();
    }
    _sockets.clear();
    _udpSocket?.close();
    _udpSocket = null;
    await _httpServer?.close(force: true);
    _httpServer = null;
  }

  void _handleClient(WebSocket ws) {
    var assignedId = 'NODE-${(1000 + _rng.nextInt(8999))}';
    _sockets[ws] = assignedId;

    void sendSync() {
      final visible = _messages.where((m) {
        final t = m['targetId'] as String?;
        return t == null || t.isEmpty || t == assignedId || m['senderId'] == assignedId;
      }).toList();
      ws.add(jsonEncode({
        'type': 'state:sync',
        'selfId': assignedId,
        'hostName': _hostName,
        'peers': _sortedPeers(),
        'messages': visible,
      }));
    }

    sendSync();

    ws.listen(
      (raw) {
        try {
          final msg = jsonDecode(raw as String) as Map<String, dynamic>;
          final type = msg['type'] as String?;
          if (type == null) return;

          if (type == 'peer:join' || type == 'peer:update') {
            final reqId = (msg['id'] as String?)?.trim();
            final idChanged = type == 'peer:join' && reqId != null && reqId.isNotEmpty && reqId != assignedId;
            if (idChanged) {
              _peers.remove(assignedId);
              assignedId = reqId;
              _sockets[ws] = assignedId;
            }
            final existing = _peers[assignedId];
            final peer = <String, dynamic>{
              'id': assignedId,
              'callsign': (msg['callsign'] as String?) ?? existing?['callsign'] ?? assignedId,
              'role': (msg['role'] as String?) ?? existing?['role'] ?? 'mobile',
              'battery': (msg['battery'] as num?)?.toInt() ?? existing?['battery'] ?? 95,
              'snr': (msg['snr'] as num?)?.toDouble() ?? existing?['snr'] ?? 10.5,
              'hopsAway': existing?['hopsAway'] ?? 0,
              'online': msg['online'] is bool ? msg['online'] : true,
              'lastSeen': DateTime.now().millisecondsSinceEpoch,
            };
            _peers[assignedId] = peer;
            if (idChanged) {
              sendSync();
            }
            _broadcast({'type': 'peers:updated', 'peers': _sortedPeers()});

            if (peer['online'] == true) {
              final queued = _storeAndForward.remove(assignedId);
              if (queued != null) {
                for (final q in queued) {
                  q['ackStatus'] = 'acked';
                  _deliverToPeers(
                    targetId: q['targetId'] as String?,
                    senderId: q['senderId'] as String,
                    payload: {'type': 'message:received', 'message': q},
                  );
                }
              }
            }
            return;
          }

          if (type == 'message:send') {
            final body = ((msg['body'] as String?) ?? '').trim();
            if (body.isEmpty) return;
            final targetId = (msg['targetId'] as String?)?.trim();
            final effectiveTarget = (targetId != null && targetId.isNotEmpty) ? targetId : null;
            final targetPeer = effectiveTarget != null ? _peers[effectiveTarget] : null;
            final hopLimit = ((msg['hopLimit'] as num?)?.toInt() ?? 3).clamp(1, 7);
            final wantAck = (msg['wantAck'] as bool?) ?? true;

            String ackStatus = wantAck ? 'acked' : 'relayed';
            if (effectiveTarget != null && (targetPeer == null || targetPeer['online'] != true)) {
              ackStatus = 'queued';
            }

            final record = <String, dynamic>{
              'id': 'msg-${DateTime.now().millisecondsSinceEpoch}-${_rng.nextInt(999)}',
              'packetId': (msg['packetId'] as String?) ?? 'PKT-${1000 + _rng.nextInt(8999)}',
              'senderId': assignedId,
              'senderCallsign': (msg['senderCallsign'] as String?) ??
                  (_peers[assignedId]?['callsign'] as String?) ??
                  assignedId,
              'channel': effectiveTarget != null ? 'DM' : ((msg['channel'] as String?) ?? '#LongFast'),
              'targetId': effectiveTarget,
              'body': body,
              'hopLimit': hopLimit,
              'hopsUsed': ackStatus == 'queued' ? 1 : (effectiveTarget != null ? 2 : 1),
              'wantAck': wantAck,
              'ackStatus': ackStatus,
              'timestamp': DateTime.now().millisecondsSinceEpoch,
            };

            _messages.add(record);
            if (_messages.length > 200) _messages.removeAt(0);

            if (ackStatus == 'queued' && effectiveTarget != null) {
              _storeAndForward.putIfAbsent(effectiveTarget, () => []).add(record);
            }

            _deliverToPeers(
              targetId: effectiveTarget,
              senderId: assignedId,
              payload: {'type': 'message:received', 'message': record},
            );
            return;
          }

          if (type == 'file:manifest') {
            final fileId = msg['id'] as String?;
            final targetId = (msg['targetId'] as String?)?.trim();
            final effectiveTarget = (targetId != null && targetId.isNotEmpty) ? targetId : null;
            if (fileId != null) {
              _fileRoutes[fileId] = _FileRouteMeta(assignedId, effectiveTarget);
            }
            _deliverToPeers(
              targetId: effectiveTarget,
              senderId: assignedId,
              payload: msg,
            );
            return;
          }

          if (type == 'file:chunk') {
            final fileId = msg['id'] as String?;
            final route = fileId != null ? _fileRoutes[fileId] : null;
            _deliverToPeers(
              targetId: route?.targetId,
              senderId: route?.senderId ?? assignedId,
              payload: msg,
            );
          }
        } catch (_) {
          // Ignore malformed client payloads
        }
      },
      onDone: () {
        _sockets.remove(ws);
        final peer = _peers[assignedId];
        if (peer != null) {
          peer['online'] = false;
          peer['lastSeen'] = DateTime.now().millisecondsSinceEpoch;
          _broadcast({'type': 'peers:updated', 'peers': _sortedPeers()});
        }
      },
      onError: (_) {
        _sockets.remove(ws);
      },
    );
  }

  List<Map<String, dynamic>> _sortedPeers() {
    final list = _peers.values.toList();
    list.sort((a, b) => (b['lastSeen'] as int).compareTo(a['lastSeen'] as int));
    return list;
  }

  void _broadcast(Map<String, dynamic> payload) {
    final encoded = jsonEncode(payload);
    for (final client in _sockets.keys.toList()) {
      if (client.readyState == WebSocket.open) {
        client.add(encoded);
      }
    }
  }

  void _deliverToPeers({
    required String? targetId,
    required String senderId,
    required Map<String, dynamic> payload,
  }) {
    if (targetId == null || targetId.isEmpty) {
      _broadcast(payload);
      return;
    }
    final encoded = jsonEncode(payload);
    for (final entry in _sockets.entries.toList()) {
      final client = entry.key;
      final peerId = entry.value;
      if (client.readyState == WebSocket.open && (peerId == targetId || peerId == senderId)) {
        client.add(encoded);
      }
    }
  }

  static Future<List<String>> getLocalIpAddresses() async {
    final ips = <String>[];
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          if (!addr.isLoopback && !ips.contains(addr.address)) {
            ips.add(addr.address);
          }
        }
      }
    } catch (_) {
      // Fallback empty
    }
    return ips;
  }

  static Future<List<DiscoveredRelay>> discoverRelays({
    Duration timeout = const Duration(seconds: 2),
  }) async {
    final foundByUrl = <String, DiscoveredRelay>{};
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;

      socket.listen((RawSocketEvent event) {
        if (event != RawSocketEvent.read) return;
        final dg = socket?.receive();
        if (dg == null) return;
        final text = utf8.decode(dg.data, allowMalformed: true).trim();
        if (text.startsWith('MESHCHAT_RELAY:')) {
          final body = text.substring('MESHCHAT_RELAY:'.length);
          final sepIdx = body.indexOf('|');
          final port = sepIdx >= 0 ? body.substring(0, sepIdx).trim() : body.trim();
          final deviceName = sepIdx >= 0 && body.substring(sepIdx + 1).trim().isNotEmpty
              ? body.substring(sepIdx + 1).trim()
              : 'Nearby Phone';
          final url = 'ws://${dg.address.address}:$port/ws';
          foundByUrl[url] = DiscoveredRelay(name: deviceName, url: url);
        }
      });

      final probe = utf8.encode('MESHCHAT_DISCOVER');
      socket.send(probe, InternetAddress('255.255.255.255'), discoveryPort);

      final localIps = await getLocalIpAddresses();
      for (final ip in localIps) {
        final parts = ip.split('.');
        if (parts.length == 4) {
          final subnetBroadcast = '${parts[0]}.${parts[1]}.${parts[2]}.255';
          socket.send(probe, InternetAddress(subnetBroadcast), discoveryPort);
        }
      }

      await Future.delayed(timeout);
    } catch (_) {
      // Ignore discovery errors
    } finally {
      socket?.close();
    }
    return foundByUrl.values.toList();
  }
}
