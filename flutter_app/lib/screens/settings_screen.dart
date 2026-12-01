import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/mesh_transport_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _callsignCtrl;
  late TextEditingController _relayCtrl;
  String _selectedBand = '865 MHz (IN)';

  static const List<String> _bands = [
    '865 MHz (IN)',
    '915 MHz (US)',
    '868 MHz (EU)',
    '433 MHz (Asia/EU)',
  ];

  @override
  void initState() {
    super.initState();
    final transport = context.read<MeshTransportService>();
    _callsignCtrl = TextEditingController(text: transport.callsign);
    _relayCtrl = TextEditingController(text: transport.relayUrl);
    _selectedBand = _bands.contains(transport.ismBand) ? transport.ismBand : _bands.first;
  }

  @override
  void dispose() {
    _callsignCtrl.dispose();
    _relayCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final transport = context.watch<MeshTransportService>();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF111827),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: transport.isHostingRelay ? const Color(0xFF10B981) : const Color(0xFF1E293B),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.wifi_tethering,
                    color: transport.isHostingRelay ? const Color(0xFF10B981) : const Color(0xFF94A3B8),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Phone-to-Phone Hotspot / Wi-Fi Mesh',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'No internet needed: turn on Mobile Hotspot (or join the same Wi-Fi) on one phone, tap Start Phone Relay Host, and connect other phones using the IP below.',
                style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        await transport.toggleLocalRelayHost();
                        if (mounted) {
                          _relayCtrl.text = transport.relayUrl;
                        }
                      },
                      icon: Icon(transport.isHostingRelay ? Icons.stop_circle_outlined : Icons.play_arrow),
                      label: Text(transport.isHostingRelay ? 'Stop Relay Host' : 'Start Phone Relay Host'),
                    ),
                  ),
                ],
              ),
              if (transport.isHostingRelay) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF05080F),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0x6610B981)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Other phones can connect to:',
                        style: TextStyle(fontSize: 12, color: Color(0xFF10B981), fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      if (transport.hostIpAddresses.isEmpty)
                        const SelectableText(
                          'ws://192.168.43.1:3000/ws',
                          style: TextStyle(fontFamily: 'monospace', fontSize: 13),
                        )
                      else
                        ...transport.hostIpAddresses.map(
                          (ip) => SelectableText(
                            'ws://$ip:3000/ws',
                            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: transport.isDiscoveringRelays ? null : transport.discoverLocalRelays,
                  icon: const Icon(Icons.radar, size: 18),
                  label: Text(transport.isDiscoveringRelays ? 'Scanning Wi-Fi / Hotspot...' : 'Find Local Phone Relays'),
                ),
              ),
              if (transport.discoveredRelayUrls.isNotEmpty) ...[
                const SizedBox(height: 8),
                ...transport.discoveredRelayUrls.map(
                  (url) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.link, color: Color(0xFF10B981)),
                    title: Text(url, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                    trailing: TextButton(
                      onPressed: () {
                        _relayCtrl.text = url;
                        transport.updateConfig(newRelayUrl: url);
                      },
                      child: const Text('Connect'),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text('Node & Radio Configuration', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        if (transport.lastConnectionError != null && !transport.isWsConnected) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0x597F1D1D),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0x80F87171)),
            ),
            child: Text(
              transport.lastConnectionError!,
              style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 12),
            ),
          ),
        ],
        TextField(
          controller: _callsignCtrl,
          decoration: const InputDecoration(
            labelText: 'Node Callsign',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _relayCtrl,
          decoration: const InputDecoration(
            labelText: 'WebSocket Mesh Relay URL',
            hintText: 'ws://192.168.x.x:3000/ws',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          value: _selectedBand,
          decoration: const InputDecoration(
            labelText: 'ISM Sub-GHz Frequency Band',
            border: OutlineInputBorder(),
          ),
          items: _bands
              .map((band) => DropdownMenuItem(value: band, child: Text(band)))
              .toList(),
          onChanged: (val) {
            if (val != null) setState(() => _selectedBand = val);
          },
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 48,
          child: FilledButton(
            onPressed: () {
              transport.updateConfig(
                newCallsign: _callsignCtrl.text,
                newRelayUrl: _relayCtrl.text,
                newBand: _selectedBand,
              );
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Radio & node settings updated')),
              );
            },
            child: const Text('Save & Connect'),
          ),
        ),
      ],
    );
  }
}
