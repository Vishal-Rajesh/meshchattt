import 'dart:convert';
import 'dart:typed_data';

enum AckStatus { transmitting, relayed, acked, queued, dropped }

enum TransferMode { hybridDualBand, pureLora }

class DiscoveredRelay {
  final String name;
  final String url;

  const DiscoveredRelay({
    required this.name,
    required this.url,
  });
}

class MeshNode {
  final String id;
  final String callsign;
  final String role;
  final int battery;
  final double snr;
  final int hopsAway;
  final bool online;
  final DateTime lastSeen;

  const MeshNode({
    required this.id,
    required this.callsign,
    required this.role,
    required this.battery,
    required this.snr,
    required this.hopsAway,
    required this.online,
    required this.lastSeen,
  });

  factory MeshNode.fromJson(Map<String, dynamic> json) {
    return MeshNode(
      id: json['id'] as String,
      callsign: json['callsign'] as String? ?? 'Node',
      role: json['role'] as String? ?? 'client',
      battery: (json['battery'] as num?)?.toInt() ?? 100,
      snr: (json['snr'] as num?)?.toDouble() ?? 8.0,
      hopsAway: (json['hopsAway'] as num?)?.toInt() ?? 0,
      online: json['online'] as bool? ?? true,
      lastSeen: json['lastSeen'] != null
          ? DateTime.fromMillisecondsSinceEpoch((json['lastSeen'] as num).toInt())
          : DateTime.now(),
    );
  }
}

class MeshMessage {
  final String id;
  final String packetId;
  final String senderId;
  final String senderCallsign;
  final String channel;
  final String? targetId;
  final String body;
  final int hopLimit;
  final int hopsUsed;
  final bool wantAck;
  final AckStatus ackStatus;
  final DateTime timestamp;

  const MeshMessage({
    required this.id,
    required this.packetId,
    required this.senderId,
    required this.senderCallsign,
    required this.channel,
    this.targetId,
    required this.body,
    required this.hopLimit,
    required this.hopsUsed,
    required this.wantAck,
    required this.ackStatus,
    required this.timestamp,
  });

  factory MeshMessage.fromJson(Map<String, dynamic> json) {
    final statusStr = json['ackStatus'] as String? ?? 'acked';
    final ack = AckStatus.values.firstWhere(
      (e) => e.name == statusStr,
      orElse: () => AckStatus.acked,
    );
    return MeshMessage(
      id: json['id'] as String,
      packetId: json['packetId'] as String? ?? 'PKT-0000',
      senderId: json['senderId'] as String,
      senderCallsign: json['senderCallsign'] as String? ?? 'Peer',
      channel: json['channel'] as String? ?? '#LongFast',
      targetId: json['targetId'] as String?,
      body: json['body'] as String,
      hopLimit: (json['hopLimit'] as num?)?.toInt() ?? 3,
      hopsUsed: (json['hopsUsed'] as num?)?.toInt() ?? 0,
      wantAck: json['wantAck'] as bool? ?? true,
      ackStatus: ack,
      timestamp: json['timestamp'] != null
          ? DateTime.fromMillisecondsSinceEpoch((json['timestamp'] as num).toInt())
          : DateTime.now(),
    );
  }

  /// Encodes message into a compact 237-byte max LoRa mesh frame:
  /// [4B Dest][4B Sender][4B PacketID][1B Flags/Hop][1B ChannelHash][<=223B Payload]
  Uint8List toLoRaFrame({required int destHash, required int senderHash, required int pktNum}) {
    final payloadBytes = utf8.encode(body);
    final clipped = payloadBytes.length > 223 ? payloadBytes.sublist(0, 223) : payloadBytes;
    final frame = Uint8List(14 + clipped.length);
    final header = ByteData.view(frame.buffer);
    header.setUint32(0, destHash, Endian.big);
    header.setUint32(4, senderHash, Endian.big);
    header.setUint32(8, pktNum, Endian.big);
    final flags = ((wantAck ? 1 : 0) << 3) | (hopLimit & 0x07);
    header.setUint8(12, flags);
    header.setUint8(13, channel.hashCode & 0xFF);
    frame.setRange(14, 14 + clipped.length, clipped);
    return frame;
  }
}

class SharedFileRecord {
  final String id;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final String sha256;
  final String senderId;
  final String senderCallsign;
  final String? targetId;
  final String? targetCallsign;
  final TransferMode mode;
  final int totalChunks;
  final int receivedChunks;
  final Uint8List? bytes;
  final DateTime timestamp;

  const SharedFileRecord({
    required this.id,
    required this.fileName,
    required this.mimeType,
    required this.sizeBytes,
    required this.sha256,
    required this.senderId,
    required this.senderCallsign,
    this.targetId,
    this.targetCallsign,
    required this.mode,
    required this.totalChunks,
    required this.receivedChunks,
    this.bytes,
    required this.timestamp,
  });

  double get progress => totalChunks == 0 ? 1.0 : (receivedChunks / totalChunks).clamp(0.0, 1.0);
  bool get isComplete => receivedChunks >= totalChunks && bytes != null;
}
