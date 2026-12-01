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

  @override
  Widget build(BuildContext context) {
    final transport = context.watch<MeshTransportService>();
    final fileService = context.watch<HybridFileService>();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF111827),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF1E293B)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Zero-Cost Off-Grid File Transfer',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              const Text(
                'LoRa Control Plane negotiates SHA-256 manifests while P2P Wi-Fi / BLE 5.0 streams chunks at \$0.00 cost.',
                style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
              ),
              const SizedBox(height: 14),
              SegmentedButton<TransferMode>(
                segments: const [
                  ButtonSegment(value: TransferMode.hybridDualBand, label: Text('Hybrid Dual-Band')),
                  ButtonSegment(value: TransferMode.pureLora, label: Text('Pure LoRa (<=25KB)')),
                ],
                selected: {_mode},
                onSelectionChanged: (set) => setState(() => _mode = set.first),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: () => fileService.pickAndSendFile(
                    channel: transport.socketChannel,
                    senderId: transport.localNodeId,
                    senderCallsign: transport.callsign,
                    mode: _mode,
                  ),
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Pick & Transmit File'),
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
        const SizedBox(height: 20),
        const Text(
          'Active & Received Transfers',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        if (fileService.transfers.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Text(
              'No files transferred yet. Pick a file above to stream to nearby peers.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF94A3B8)),
            ),
          )
        else
          ...fileService.transfers.map((item) {
            final kb = (item.sizeBytes / 1024).toStringAsFixed(1);
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF111827),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF1E293B)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          item.fileName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                      ),
                      Text('$kb KB', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'From ${item.senderCallsign} · ${item.receivedChunks}/${item.totalChunks} chunks · SHA-256 ${item.sha256.substring(0, 10)}...',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                  ),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(value: item.progress),
                  if (item.isComplete) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        onPressed: () => fileService.exportReceivedFile(item),
                        icon: const Icon(Icons.download, size: 16),
                        label: const Text('Save / Share File'),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
      ],
    );
  }
}
