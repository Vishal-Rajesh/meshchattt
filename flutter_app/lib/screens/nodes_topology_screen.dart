import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/mesh_transport_service.dart';

class NodesTopologyScreen extends StatelessWidget {
  const NodesTopologyScreen({super.key});

  static const List<Color> _avatarPalette = [
    Color(0xFF10B981),
    Color(0xFF6366F1),
    Color(0xFF0EA5E9),
    Color(0xFFF59E0B),
    Color(0xFFEC4899),
    Color(0xFF8B5CF6),
  ];

  Color _avatarColor(String name) {
    final code = name.runes.fold<int>(0, (a, b) => a + b);
    return _avatarPalette[code % _avatarPalette.length];
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return 'P';
    if (parts.length == 1) return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final transport = context.watch<MeshTransportService>();
    final otherPeople = transport.nodes.where((n) => n.id != transport.localNodeId).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Nearby People (${otherPeople.length})',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            FilledButton.tonalIcon(
              onPressed: transport.isBleScanning ? null : transport.scanBleRadios,
              icon: const Icon(Icons.bluetooth_searching_rounded, size: 18),
              label: Text(transport.isBleScanning ? 'Scanning...' : 'Pair Radio'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (transport.discoveredBleDevices.isNotEmpty) ...[
          const Text('Hardware LoRa Radios', style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8))),
          const SizedBox(height: 8),
          ...transport.discoveredBleDevices.map((res) {
            final name = res.device.platformName.isEmpty ? 'LoRa Radio' : res.device.platformName;
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF121A2B),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF1E293B)),
              ),
              child: ListTile(
                leading: const Icon(Icons.bluetooth_rounded, color: Color(0xFF6366F1)),
                title: Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('Signal: ${res.rssi} dBm'),
                trailing: TextButton(
                  onPressed: () => transport.connectBleRadio(res.device),
                  child: const Text('Pair'),
                ),
              ),
            );
          }),
          const SizedBox(height: 14),
        ],
        if (otherPeople.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF121A2B),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF1E293B)),
            ),
            child: Column(
              children: [
                const Icon(Icons.group_outlined, size: 32, color: Color(0xFF64748B)),
                const SizedBox(height: 8),
                const Text('No people connected yet', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                const Text(
                  'Once another person joins the same hotspot or Wi-Fi mesh, their name appears here for instant 1-to-1 messaging.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => transport.setTabIndex(3),
                  child: const Text('Go to Connect'),
                ),
              ],
            ),
          )
        else
          ...otherPeople.map((node) {
            final signalText = node.snr >= 9 ? 'Strong signal' : 'Good signal';
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF121A2B),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF1E293B)),
              ),
              child: Row(
                children: [
                  Stack(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: _avatarColor(node.callsign),
                        child: Text(
                          _initials(node.callsign),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: node.online ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                            border: Border.all(color: const Color(0xFF121A2B), width: 2),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(node.callsign, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                        const SizedBox(height: 2),
                        Text(
                          '${node.online ? "Online" : "Offline"} · $signalText · Battery ${node.battery}%',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonal(
                    onPressed: () => transport.openDirectChat(node.id),
                    child: const Text('Message'),
                  ),
                ],
              ),
            );
          }),
        const SizedBox(height: 16),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF121A2B),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF1E293B)),
          ),
          child: ExpansionTile(
            shape: const Border(),
            title: const Text('Activity Log', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            children: transport.protocolLogs
                .take(10)
                .map(
                  (log) => Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        log,
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 11, color: Color(0xFF94A3B8)),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }
}
