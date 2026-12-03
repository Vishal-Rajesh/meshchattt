import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/mesh_models.dart';

class HybridFileService extends ChangeNotifier {
  static const int pureLoraMaxBytes = 25 * 1024; // 25 KB 1% ISM duty-cycle guard
  static const int pureLoraMtu = 200;
  static const int hybridChunkSize = 64 * 1024; // 64 KB P2P Wi-Fi / BLE 5.0 chunk

  final List<SharedFileRecord> transfers = [];
  final Map<String, List<Uint8List?>> _incomingBuffers = {};
  final Map<String, SharedFileRecord> _pendingMeta = {};
  String? lastError;

  Future<bool> pickAndSendFile({
    required WebSocketChannel? channel,
    required String senderId,
    required String senderCallsign,
    required TransferMode mode,
    String? targetId,
    String? targetCallsign,
  }) async {
    lastError = null;
    if (channel == null) {
      lastError = 'Not connected yet. Open the Connect tab to host or join a nearby phone first.';
      notifyListeners();
      return false;
    }
    final picked = await FilePicker.platform.pickFiles(withData: true);
    if (picked == null || picked.files.isEmpty) return false;

    final file = picked.files.first;
    final bytes = file.bytes ?? (file.path != null ? await File(file.path!).readAsBytes() : null);
    if (bytes == null) {
      lastError = 'Unable to read selected file.';
      notifyListeners();
      return false;
    }

    if (mode == TransferMode.pureLora && bytes.length > pureLoraMaxBytes) {
      lastError =
          '${file.name} (${(bytes.length / 1024).toStringAsFixed(1)} KB) exceeds the 25 KB LoRa limit. Switch to Fast Wi-Fi mode.';
      notifyListeners();
      return false;
    }

    final chunkSize = mode == TransferMode.pureLora ? pureLoraMtu : hybridChunkSize;
    final totalChunks = (bytes.length / chunkSize).ceil().clamp(1, 100000);
    final sha256Hex = sha256.convert(bytes).toString();
    final transferId = 'FILE-${DateTime.now().millisecondsSinceEpoch}';
    final cleanTargetId = (targetId != null && targetId.trim().isNotEmpty) ? targetId.trim() : null;
    final cleanTargetName = cleanTargetId != null ? (targetCallsign ?? 'Direct Peer') : null;

    final record = SharedFileRecord(
      id: transferId,
      fileName: file.name,
      mimeType: _guessMime(file.name),
      sizeBytes: bytes.length,
      sha256: sha256Hex,
      senderId: senderId,
      senderCallsign: senderCallsign,
      targetId: cleanTargetId,
      targetCallsign: cleanTargetName,
      mode: mode,
      totalChunks: totalChunks,
      receivedChunks: 0,
      bytes: bytes,
      timestamp: DateTime.now(),
    );

    transfers.insert(0, record);
    notifyListeners();

    channel.sink.add(jsonEncode({
      'type': 'file:manifest',
      'id': transferId,
      'fileName': file.name,
      'mimeType': record.mimeType,
      'sizeBytes': bytes.length,
      'sha256': sha256Hex,
      'senderId': senderId,
      'senderCallsign': senderCallsign,
      if (cleanTargetId != null) 'targetId': cleanTargetId,
      if (cleanTargetName != null) 'targetCallsign': cleanTargetName,
      'mode': mode == TransferMode.hybridDualBand ? 'hybrid' : 'pure-lora',
      'totalChunks': totalChunks,
    }));

    for (int i = 0; i < totalChunks; i++) {
      final start = i * chunkSize;
      final end = (start + chunkSize).clamp(0, bytes.length);
      final slice = bytes.sublist(start, end);
      channel.sink.add(jsonEncode({
        'type': 'file:chunk',
        'id': transferId,
        'index': i,
        'data': base64Encode(slice),
      }));
      _updateChunkProgress(transferId, i + 1, bytes);
      await Future.delayed(Duration(milliseconds: mode == TransferMode.pureLora ? 45 : 10));
    }

    return true;
  }

  void handleIncomingManifest(Map<String, dynamic> data) {
    final id = data['id'] as String;
    if (transfers.any((t) => t.id == id)) return;
    final total = (data['totalChunks'] as num).toInt();
    _incomingBuffers[id] = List<Uint8List?>.filled(total, null);

    final record = SharedFileRecord(
      id: id,
      fileName: data['fileName'] as String,
      mimeType: data['mimeType'] as String? ?? 'application/octet-stream',
      sizeBytes: (data['sizeBytes'] as num).toInt(),
      sha256: data['sha256'] as String,
      senderId: data['senderId'] as String,
      senderCallsign: data['senderCallsign'] as String? ?? 'Peer',
      targetId: data['targetId'] as String?,
      targetCallsign: data['targetCallsign'] as String?,
      mode: data['mode'] == 'pure-lora' ? TransferMode.pureLora : TransferMode.hybridDualBand,
      totalChunks: total,
      receivedChunks: 0,
      timestamp: DateTime.now(),
    );
    _pendingMeta[id] = record;
    transfers.insert(0, record);
    notifyListeners();
  }

  void handleIncomingChunk(Map<String, dynamic> data) {
    final id = data['id'] as String;
    final index = (data['index'] as num).toInt();
    final buf = _incomingBuffers[id];
    final meta = _pendingMeta[id];
    if (buf == null || meta == null || index < 0 || index >= buf.length) return;

    buf[index] = base64Decode(data['data'] as String);
    final count = buf.where((e) => e != null).length;

    Uint8List? completed;
    if (count == meta.totalChunks) {
      final builder = BytesBuilder();
      for (final part in buf) {
        if (part != null) builder.add(part);
      }
      final assembled = builder.toBytes();
      final actualHash = sha256.convert(assembled).toString();
      if (actualHash == meta.sha256) {
        completed = assembled;
      } else {
        lastError = 'Integrity check failed for ${meta.fileName}';
      }
    }
    _updateChunkProgress(id, count, completed);
  }

  void _updateChunkProgress(String id, int received, Uint8List? finalBytes) {
    final idx = transfers.indexWhere((t) => t.id == id);
    if (idx < 0) return;
    final prev = transfers[idx];
    transfers[idx] = SharedFileRecord(
      id: prev.id,
      fileName: prev.fileName,
      mimeType: prev.mimeType,
      sizeBytes: prev.sizeBytes,
      sha256: prev.sha256,
      senderId: prev.senderId,
      senderCallsign: prev.senderCallsign,
      targetId: prev.targetId,
      targetCallsign: prev.targetCallsign,
      mode: prev.mode,
      totalChunks: prev.totalChunks,
      receivedChunks: received,
      bytes: finalBytes ?? prev.bytes,
      timestamp: prev.timestamp,
    );
    notifyListeners();
  }

  Future<void> exportReceivedFile(SharedFileRecord record) async {
    if (record.bytes == null) return;
    final dir = await getTemporaryDirectory();
    final outFile = File('${dir.path}/${record.fileName}');
    await outFile.writeAsBytes(record.bytes!);
    await Share.shareXFiles([XFile(outFile.path)], text: 'MeshChat Off-Grid File (${record.sha256})');
  }

  String _guessMime(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.gpx')) return 'application/gpx+xml';
    if (lower.endsWith('.csv')) return 'text/csv';
    return 'application/octet-stream';
  }
}
