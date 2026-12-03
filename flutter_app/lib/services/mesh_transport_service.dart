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
  String callsign = 'My Phone';
  String ismBand = '865 MHz (IN)';
  String activeChannel = '#LongFast';
  String? activeDirectPeerId;
  bool isViewingConversation = false;
  int currentTabIndex = 0;

  bool isWsConnected = false;
  bool isOfflineMode = false;
  bool isBleScanning = false;
  bool isHostingRelay = false;
  bool isDiscoveringRelays = false;
  String? connectedHostName;
  List<String> hostIpAddresses = [];
  List<DiscoveredRelay> discoveredRelays = [];
  String? lastConnectionError;

  BluetoothDevice? connectedBleRadio;
  List<ScanResult> discoveredBleDevices = [];

  final List<MeshNode> nodes = [];
  final List<MeshMessage> messages = [];
  final List<String> protocolLogs = [];
  final Map<String, int> unreadByConversation = {};
  final List<Map<String, dynamic>> _pendingOutbound = [];
  final LocalRelayServer _localRelay = LocalRelayServer();

  WebSocketChannel? _channel;
  StreamSubscription? _wsSub;
  StreamSubscription? _bleScanSub;
  void Function(Map<String, dynamic> event)? onFileEvent;

  WebSocketChannel? get socketChannel => isWsConnected ? _channel : null;

  String get statusLabel {
    if (isOfflineMode) return 'Offline (Queueing)';
    if (isHostingRelay) return 'Hosting nearby';
    if (isWsConnected) {
      if (connectedHostName != null && connectedHostName!.isNotEmpty) {
        return 'Connected to $connectedHostName';
      }
      return 'Connected';
    }
    return 'Not connected';
  }

  int get totalUnreadCount {
    var total = 0;
    for (final v in unreadByConversation.values) {
      total += v;
    }
    return total;
  }

  int unreadCountFor(String key) => unreadByConversation[key] ?? 0;

  MeshTransportService() {
    _appendLog('[INIT] MeshChat ready as "$callsign" ($ismBand).');
    connectRelay();
  }

  void _appendLog(String line) {
    protocolLogs.insert(0, line);
    if (protocolLogs.length > 40) protocolLogs.removeLast();
    notifyListeners();
  }

  void setTabIndex(int index) {
    currentTabIndex = index;
    if (index == 0 && isViewingConversation) {
      final key = activeDirectPeerId ?? activeChannel;
      unreadByConversation.remove(key);
    }
    notifyListeners();
  }

  void setChannel(String channel) {
    activeChannel = channel;
    activeDirectPeerId = null;
    unreadByConversation.remove(channel);
    notifyListeners();
  }

  void openChannelChat(String channel) {
    activeChannel = channel;
    activeDirectPeerId = null;
    isViewingConversation = true;
    currentTabIndex = 0;
    unreadByConversation.remove(channel);
    notifyListeners();
  }

  void openDirectChat(String peerId) {
    activeDirectPeerId = peerId;
    isViewingConversation = true;
    currentTabIndex = 0;
    unreadByConversation.remove(peerId);
    notifyListeners();
  }

  void closeConversation() {
    isViewingConversation = false;
    notifyListeners();
  }

  MeshNode? peerById(String id) {
    for (final n in nodes) {
      if (n.id == id) return n;
    }
    return null;
  }

  void updateConfig({String? newCallsign, String? newRelayUrl, String? newBand}) {
    if (newCallsign != null && newCallsign.trim().isNotEmpty) {
      callsign = newCallsign.trim();
      _localRelay.updateHostName(callsign);
    }
    if (newBand != null) ismBand = newBand;
    if (newRelayUrl != null && newRelayUrl.trim().isNotEmpty && newRelayUrl.trim() != relayUrl) {
      relayUrl = newRelayUrl.trim();
      connectedHostName = null;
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
      connectedHostName = null;
      _appendLog('[HOST] Local hosting stopped.');
      notifyListeners();
      return;
    }

    try {
      hostIpAddresses = await _localRelay.start(
        port: LocalRelayServer.defaultPort,
        hostName: callsign,
      );
      isHostingRelay = true;
      connectedHostName = callsign;
      relayUrl = 'ws://127.0.0.1:${LocalRelayServer.defaultPort}/ws';
      lastConnectionError = null;
      _appendLog('[HOST] Hosting nearby mesh as "$callsign".');
      connectRelay();
    } catch (e) {
      lastConnectionError = 'Could not start nearby host on this phone.';
      _appendLog('[ERR] Host start failed: $e');
      notifyListeners();
    }
  }

  Future<void> discoverLocalRelays() async {
    if (isDiscoveringRelays) return;
    isDiscoveringRelays = true;
    discoveredRelays = [];
    notifyListeners();

    try {
      discoveredRelays = await LocalRelayServer.discoverRelays();
      if (discoveredRelays.isEmpty) {
        _appendLog('[SCAN] No nearby phone hosts found yet.');
      } else {
        final names = discoveredRelays.map((r) => r.name).join(', ');
        _appendLog('[SCAN] Found nearby hosts: $names');
      }
    } finally {
      isDiscoveringRelays = false;
      notifyListeners();
    }
  }

  void connectToDiscoveredRelay(DiscoveredRelay relay) {
    relayUrl = relay.url;
    connectedHostName = relay.name;
    _appendLog('[CONN] Connecting to ${relay.name}...');
    connectRelay();
  }

  void toggleOfflineSimulation() {
    isOfflineMode = !isOfflineMode;
    _sendWs({
      'type': 'peer:update',
      'callsign': callsign,
      'online': !isOfflineMode,
    });
    _appendLog('[STATUS] ${isOfflineMode ? "Offline mode active (queuing messages)" : "Back online"}');
    notifyListeners();
  }

  void connectRelay() {
    _wsSub?.cancel();
    _channel?.sink.close();
    isWsConnected = false;
    lastConnectionError = null;

    final trimmedUrl = relayUrl.trim();
    if (trimmedUrl.isEmpty) {
      lastConnectionError = 'Connection address cannot be empty.';
      notifyListeners();
      return;
    }

    try {
      final uri = Uri.parse(trimmedUrl);
      if (!uri.hasScheme || (uri.scheme != 'ws' && uri.scheme != 'wss')) {
        lastConnectionError = 'Custom server URL must start with ws:// or wss://';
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
          lastConnectionError = 'Could not reach nearby host. Make sure both phones are on the same hotspot or Wi-Fi.';
          _appendLog('[WARN] Connection error: $err');
          notifyListeners();
        },
        onDone: () {
          isWsConnected = false;
          _appendLog('[INFO] Disconnected from host.');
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
      lastConnectionError = 'Could not connect to nearby host.';
      _appendLog('[ERR] WebSocket connect error: $e');
      notifyListeners();
    }
  }

  void _handleServerEvent(Map<String, dynamic> event) {
    final type = event['type'] as String?;
    switch (type) {
      case 'state:sync':
        final host = event['hostName'] as String?;
        if (host != null && host.trim().isNotEmpty) {
          connectedHostName = host.trim();
        }
        nodes
          ..clear()
          ..addAll((event['peers'] as List<dynamic>).map((e) => MeshNode.fromJson(e as Map<String, dynamic>)));
        messages
          ..clear()
          ..addAll((event['messages'] as List<dynamic>).map((e) => MeshMessage.fromJson(e as Map<String, dynamic>)));
        isWsConnected = true;
        _appendLog('[SYNC] Synced ${nodes.length} people and ${messages.length} messages.');
        if (_pendingOutbound.isNotEmpty) {
          final toFlush = List<Map<String, dynamic>>.from(_pendingOutbound);
          _pendingOutbound.clear();
          for (final pkt in toFlush) {
            _sendWs(pkt);
          }
          _appendLog('[FLUSH] Delivered ${toFlush.length} queued message(s).');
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
        final isNew = idx < 0;
        if (!isNew) {
          messages[idx] = msg;
        } else {
          messages.add(msg);
          if (msg.senderId != localNodeId) {
            final convKey = msg.targetId != null
                ? (msg.senderId == localNodeId ? msg.targetId! : msg.senderId)
                : msg.channel;
            final currentlyOpen = currentTabIndex == 0 &&
                isViewingConversation &&
                ((msg.targetId != null && activeDirectPeerId == convKey) ||
                    (msg.targetId == null && activeDirectPeerId == null && activeChannel == convKey));
            if (!currentlyOpen) {
              unreadByConversation[convKey] = (unreadByConversation[convKey] ?? 0) + 1;
            }
          }
        }
        _appendLog('[RX] From ${msg.senderCallsign} · ${msg.ackStatus.name.toUpperCase()}');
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
      final destName = targetId != null ? (peerById(targetId)?.callsign ?? 'Peer') : activeChannel;
      _appendLog('[TX] Sent to $destName');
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
      _appendLog('[QUEUE] Message saved locally until connected.');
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
      _appendLog('[BLE] Scan unavailable: $e');
    } finally {
      isBleScanning = false;
      notifyListeners();
    }
  }

  Future<void> connectBleRadio(BluetoothDevice device) async {
    await device.connect(autoConnect: false);
    connectedBleRadio = device;
    _appendLog('[BLE] Paired with ${device.platformName.isEmpty ? "LoRa Radio" : device.platformName}');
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
