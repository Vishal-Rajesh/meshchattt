import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/mesh_models.dart';
import 'local_relay_server.dart';

class MeshTransportService extends ChangeNotifier {
  static const String _defaultRelayUrl = String.fromEnvironment(
    'RELAY_URL',
    defaultValue: 'ws://10.0.2.2:3000/ws',
  );

  String relayUrl = _defaultRelayUrl;
  String localNodeId = 'FL-${DateTime.now().millisecondsSinceEpoch % 10000}';
  String callsign = 'Mobile-Alpha';
  String ismBand = '865 MHz (IN)';
  String activeChannel = '#LongFast';

  bool isWsConnected = false;
  bool isOfflineMode = false;
  bool isBleScanning = false;
  bool isHostingRelay = false;
  bool isDiscoveringRelays = false;
  List<String> hostIpAddresses = [];
  List<String> discoveredRelayUrls = [];
  String? lastConnectionError;

  BluetoothDevice? connectedBleRadio;
  List<ScanResult> discoveredBleDevices = [];

  final List<MeshNode> nodes = [];
  final List<MeshMessage> messages = [];
  final List<String> protocolLogs = [];
  final List<Map<String, dynamic>> _pendingOutbound = [];
  final LocalRelayServer _localRelay = LocalRelayServer();

  WebSocketChannel? _channel;
  StreamSubscription? _wsSub;
  StreamSubscription? _bleScanSub;
  void Function(Map<String, dynamic> event)? onFileEvent;

  WebSocketChannel? get socketChannel => isWsConnected ? _channel : null;

  MeshTransportService() {
    _appendLog('[INIT] MeshChat Flutter node $localNodeId initialized ($ismBand).');
    connectRelay();
  }

  void _appendLog(String line) {
    protocolLogs.insert(0, line);
    if (protocolLogs.length > 40) protocolLogs.removeLast();
    notifyListeners();
  }

  void setChannel(String channel) {
    activeChannel = channel;
    notifyListeners();
  }

  void updateConfig({String? newCallsign, String? newRelayUrl, String? newBand}) {
    if (newCallsign != null && newCallsign.trim().isNotEmpty) {
      callsign = newCallsign.trim();
    }
    if (newBand != null) ismBand = newBand;
    if (newRelayUrl != null && newRelayUrl.trim().isNotEmpty && newRelayUrl.trim() != relayUrl) {
      relayUrl = newRelayUrl.trim();
      connectRelay();
      return;
    }
    _sendWs({
      'type': 'peer:update',
      'callsign': callsign,
      'online': !isOfflineMode,
    });
    notifyListeners();
  }

  Future<void> toggleLocalRelayHost() async {
    if (isHostingRelay) {
      await _localRelay.stop();
      isHostingRelay = false;
      hostIpAddresses = [];
      _appendLog('[HOST] Local phone relay stopped.');
      notifyListeners();
      return;
    }

    try {
      hostIpAddresses = await _localRelay.start(port: LocalRelayServer.defaultPort);
      isHostingRelay = true;
      relayUrl = 'ws://127.0.0.1:${LocalRelayServer.defaultPort}/ws';
      lastConnectionError = null;
      _appendLog(
        '[HOST] Local relay started on port ${LocalRelayServer.defaultPort}. Share IP: ${hostIpAddresses.join(", ")}',
      );
      connectRelay();
    } catch (e) {
      lastConnectionError = 'Failed to start host relay: $e';
      _appendLog('[ERR] $lastConnectionError');
      notifyListeners();
    }
  }

  Future<void> discoverLocalRelays() async {
    if (isDiscoveringRelays) return;
    isDiscoveringRelays = true;
    discoveredRelayUrls = [];
    notifyListeners();

    try {
      discoveredRelayUrls = await LocalRelayServer.discoverRelays();
      if (discoveredRelayUrls.isEmpty) {
        _appendLog('[SCAN] No Wi-Fi/Hotspot relays found yet.');
      } else {
        _appendLog('[SCAN] Found relays: ${discoveredRelayUrls.join(", ")}');
      }
    } finally {
      isDiscoveringRelays = false;
      notifyListeners();
    }
  }

  void toggleOfflineSimulation() {
    isOfflineMode = !isOfflineMode;
    _sendWs({
      'type': 'peer:update',
      'callsign': callsign,
      'online': !isOfflineMode,
    });
    _appendLog('[RADIO] Local node status set to ${isOfflineMode ? "OFFLINE (Store-and-Forward active)" : "ONLINE"}');
    notifyListeners();
  }

  void connectRelay() {
    _wsSub?.cancel();
    _channel?.sink.close();
    isWsConnected = false;
    lastConnectionError = null;

    final trimmedUrl = relayUrl.trim();
    if (trimmedUrl.isEmpty) {
      lastConnectionError = 'Relay URL cannot be empty.';
      notifyListeners();
      return;
    }

    try {
      final uri = Uri.parse(trimmedUrl);
      if (!uri.hasScheme || (uri.scheme != 'ws' && uri.scheme != 'wss')) {
        lastConnectionError = 'Relay URL must start with ws:// or wss://';
        _appendLog('[ERR] $lastConnectionError');
        notifyListeners();
        return;
      }

      _channel = WebSocketChannel.connect(uri);
      _wsSub = _channel!.stream.listen(
        (raw) {
          isWsConnected = true;
          lastConnectionError = null;
          final data = jsonDecode(raw as String) as Map<String, dynamic>;
          _handleServerEvent(data);
        },
        onError: (err) {
          isWsConnected = false;
          lastConnectionError = 'Could not connect to $trimmedUrl';
          _appendLog('[WARN] Relay connection error: $err');
          notifyListeners();
        },
        onDone: () {
          isWsConnected = false;
          _appendLog('[INFO] Relay disconnected.');
          notifyListeners();
        },
      );

      _sendWs({
        'type': 'peer:join',
        'id': localNodeId,
        'callsign': callsign,
        'role': isHostingRelay ? 'relay' : 'mobile',
        'online': !isOfflineMode,
      });
    } catch (e) {
      isWsConnected = false;
      lastConnectionError = 'Failed to connect: $e';
      _appendLog('[ERR] Failed to open WebSocket relay: $e');
      notifyListeners();
    }
  }

  void _handleServerEvent(Map<String, dynamic> event) {
    final type = event['type'] as String?;
    switch (type) {
      case 'state:sync':
        nodes
          ..clear()
          ..addAll((event['peers'] as List<dynamic>).map((e) => MeshNode.fromJson(e as Map<String, dynamic>)));
        messages
          ..clear()
          ..addAll((event['messages'] as List<dynamic>).map((e) => MeshMessage.fromJson(e as Map<String, dynamic>)));
        isWsConnected = true;
        _appendLog('[SYNC] Synchronized ${nodes.length} peers and ${messages.length} mesh packets.');
        if (_pendingOutbound.isNotEmpty) {
          final toFlush = List<Map<String, dynamic>>.from(_pendingOutbound);
          _pendingOutbound.clear();
          for (final pkt in toFlush) {
            _sendWs(pkt);
          }
          _appendLog('[FLUSH] Sent ${toFlush.length} queued local packet(s) to relay.');
        }
        break;
      case 'peers:updated':
        nodes
          ..clear()
          ..addAll((event['peers'] as List<dynamic>).map((e) => MeshNode.fromJson(e as Map<String, dynamic>)));
        break;
      case 'message:received':
        final msg = MeshMessage.fromJson(event['message'] as Map<String, dynamic>);
        final idx = messages.indexWhere((m) => m.id == msg.id || m.packetId == msg.packetId);
        if (idx >= 0) {
          messages[idx] = msg;
        } else {
          messages.add(msg);
        }
        _appendLog('[RX] ${msg.packetId} (${msg.channel}) from ${msg.senderCallsign} • ${msg.ackStatus.name.toUpperCase()}');
        break;
      case 'file:manifest':
      case 'file:chunk':
        onFileEvent?.call(event);
        break;
    }
    notifyListeners();
  }

  void _sendWs(Map<String, dynamic> payload) {
    if (_channel == null) return;
    try {
      _channel!.sink.add(jsonEncode(payload));
    } catch (_) {
      isWsConnected = false;
    }
  }

  Future<void> sendMessage({
    required String body,
    String? targetId,
    int hopLimit = 3,
    bool wantAck = true,
  }) async {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return;

    final pktId = 'PKT-${1000 + (DateTime.now().millisecondsSinceEpoch % 8999)}';
    final payload = {
      'type': 'message:send',
      'packetId': pktId,
      'senderId': localNodeId,
      'senderCallsign': callsign,
      'channel': targetId != null ? 'DM' : activeChannel,
      'targetId': targetId,
      'body': trimmed,
      'hopLimit': hopLimit,
      'wantAck': wantAck,
    };

    if (isWsConnected && _channel != null) {
      _sendWs(payload);
      _appendLog('[TX] $pktId -> ${targetId ?? activeChannel} (TTL: $hopLimit)');
    } else {
      _pendingOutbound.add(payload);
      messages.add(
        MeshMessage(
          id: 'local-$pktId',
          packetId: pktId,
          senderId: localNodeId,
          senderCallsign: callsign,
          channel: targetId != null ? 'DM' : activeChannel,
          targetId: targetId,
          body: trimmed,
          hopLimit: hopLimit,
          hopsUsed: 0,
          wantAck: wantAck,
          ackStatus: AckStatus.queued,
          timestamp: DateTime.now(),
        ),
      );
      _appendLog('[QUEUE] $pktId stored locally until relay or BLE link is active.');
      notifyListeners();
    }
  }

  Future<void> scanBleRadios() async {
    if (isBleScanning) return;
    discoveredBleDevices.clear();
    isBleScanning = true;
    notifyListeners();

    try {
      await _bleScanSub?.cancel();
      _bleScanSub = FlutterBluePlus.scanResults.listen((results) {
        discoveredBleDevices = results;
        notifyListeners();
      });
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 6));
    } catch (e) {
      _appendLog('[BLE] Scan unavailable on current host: $e');
    } finally {
      isBleScanning = false;
      notifyListeners();
    }
  }

  Future<void> connectBleRadio(BluetoothDevice device) async {
    await device.connect(autoConnect: false);
    connectedBleRadio = device;
    _appendLog('[BLE] Connected to LoRa hardware radio: ${device.platformName}');
    notifyListeners();
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _bleScanSub?.cancel();
    _channel?.sink.close();
    _localRelay.stop();
    super.dispose();
  }
}
