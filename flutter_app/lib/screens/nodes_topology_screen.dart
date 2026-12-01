import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/mesh_transport_service.dart';

class NodesTopologyScreen extends StatelessWidget {
  const NodesTopologyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final transport = context.watch<MeshTransportService>();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Discovered Mesh Peers (${transport.nodes.length})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            FilledButton.tonalIcon(
              onPressed: transport.isBleScanning ? null : transport.scanBleRadios,
              icon: const Icon(Icons.bluetooth_searching, size: 18),
              label: Text(transport.isBleScanning ? 'Scanning...' : 'Scan BLE Radio'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (transport.discoveredBleDevices.isNotEmpty) ...[
          const Text('Nearby BLE LoRa Transceivers', style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8))),
          const SizedBox(height: 8),
          ...transport.discoveredBleDevices.map((res) {
            final name = res.device.platformName.isEmpty ? res.device.remoteId.str : res.device.platformName;
            return ListTile(
              tileColor: const Color(0xFF111827),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              leading: const Icon(Icons.bluetooth, color: Color(0xFF6366F1)),
              title: Text(name),
              subtitle: Text('RSSI: ${res.rssi} dBm'),
              trailing: TextButton(
                onPressed: () => transport.connectBleRadio(res.device),
                child: const Text('Pair'),
              ),
            );
          }),
          const SizedBox(height: 16),
        ],
        ...transport.nodes.map((node) {
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF111827),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.router,
                  color: node.online ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(node.callsign, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                      Text(
                        '${node.role} · SNR ${node.snr.toStringAsFixed(1)} dB · ${node.hopsAway} hops · Battery ${node.battery}%',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                      ),
                    ],
                  ),
                ),
                Text(
                  node.online ? 'Online' : 'Offline',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: node.online ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                  ),
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 16),
        const Text('Radio Event Stream', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF05080F),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF1E293B)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: transport.protocolLogs
                .take(12)
                .map((log) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(log, style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Color(0xFFCBD5E1))),
                    ))
                .toList(),
          ),
        ),
      ],
    );
  }
}
