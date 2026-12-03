import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/mesh_models.dart';
import '../services/hybrid_file_service.dart';
import '../services/mesh_transport_service.dart';

class FileShareScreen extends StatefulWidget {
  const FileShareScreen({super.key});

  @override
  State<FileShareScreen> createState() => _FileShareScreenState();
}

class _FileShareScreenState extends State<FileShareScreen> {
  TransferMode _mode = TransferMode.hybridDualBand;
  String? _selectedTargetId;

  @override
  Widget build(BuildContext context) {
    final transport = context.watch<MeshTransportService>();
    final fileService = context.watch<HybridFileService>();
    final peers = transport.nodes.where((n) => n.id != transport.localNodeId).toList();

    final validTargetId = peers.any((p) => p.id == _selectedTargetId) ? _selectedTargetId : null;
    final selectedPeer = validTargetId != null ? transport.peerById(validTargetId) : null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFF121A2B),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFF1E293B)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Share Files Off-Grid',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              const Text(
                'Send documents, photos, or routes privately to one person or everyone nearby — no internet needed.',
                style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String?>(
                value: validTargetId,
                decoration: const InputDecoration(
                  labelText: 'Send To',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Everyone Nearby (Broadcast)'),
                  ),
                  ...peers.map(
                    (p) => DropdownMenuItem<String?>(
                      value: p.id,
                      child: Text('${p.callsign} (Private 1-to-1)'),
                    ),
                  ),
                ],
                onChanged: (val) => setState(() => _selectedTargetId = val),
              ),
              const SizedBox(height: 14),
              SegmentedButton<TransferMode>(
                segments: const [
                  ButtonSegment(
                    value: TransferMode.hybridDualBand,
                    icon: Icon(Icons.bolt_rounded, size: 16),
                    label: Text('Fast Wi-Fi'),
                  ),
                  ButtonSegment(
                    value: TransferMode.pureLora,
                    icon: Icon(Icons.sensors_rounded, size: 16),
                    label: Text('LoRa <= 25 KB'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (set) => setState(() => _mode = set.first),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: () => fileService.pickAndSendFile(
                    channel: transport.socketChannel,
                    senderId: transport.localNodeId,
                    senderCallsign: transport.callsign,
                    mode: _mode,
                    targetId: selectedPeer?.id,
                    targetCallsign: selectedPeer?.callsign,
                  ),
                  icon: const Icon(Icons.upload_file_rounded),
                  label: Text(
                    selectedPeer != null
                        ? 'Send File to ${selectedPeer.callsign}'
                        : 'Choose & Send File',
                  ),
                ),
              ),
              if (fileService.lastError != null) ...[
                const SizedBox(height: 12),
                Text(
                  fileService.lastError!,
                  style: const TextStyle(color: Color(0xFFF87171), fontSize: 13),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 22),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Recent Transfers',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
            Text(
              '${fileService.transfers.length} files',
              style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (fileService.transfers.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
            decoration: BoxDecoration(
              color: const Color(0xFF121A2B),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: const Text(
              'No files shared yet. Pick a recipient and select a file above.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
            ),
          )
        else
          ...fileService.transfers.map((item) {
            final sizeLabel = item.sizeBytes >= 1024 * 1024
                ? '${(item.sizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB'
                : '${(item.sizeBytes / 1024).toStringAsFixed(1)} KB';
            final isMine = item.senderId == transport.localNodeId;
            final routeText = item.targetCallsign != null
                ? (isMine ? 'To ${item.targetCallsign} (Private)' : 'From ${item.senderCallsign} (Private)')
                : 'From ${item.senderCallsign} · Everyone';

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: const Color(0xFF121A2B),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF1E293B)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.insert_drive_file_rounded, color: Color(0xFF10B981), size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.fileName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$sizeLabel · $routeText',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: item.progress,
                      minHeight: 6,
                      backgroundColor: const Color(0xFF090E1A),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        item.isComplete ? 'Verified · Ready' : '${item.receivedChunks}/${item.totalChunks} parts',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: item.isComplete ? const Color(0xFF10B981) : const Color(0xFF94A3B8),
                        ),
                      ),
                      if (item.isComplete)
                        OutlinedButton.icon(
                          onPressed: () => fileService.exportReceivedFile(item),
                          icon: const Icon(Icons.download_rounded, size: 16),
                          label: const Text('Save / Share'),
                        ),
                    ],
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}
