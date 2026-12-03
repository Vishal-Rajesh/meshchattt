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
        // Card 1: Your Name & Region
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
              const Text('Your Profile', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text(
                'Other people nearby will see this name instead of your phone address.',
                style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _callsignCtrl,
                decoration: const InputDecoration(
                  labelText: 'Your Name / Device Name',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _selectedBand,
                decoration: const InputDecoration(
                  labelText: 'LoRa Radio Region',
                  prefixIcon: Icon(Icons.public_rounded),
                ),
                items: _bands.map((band) => DropdownMenuItem(value: band, child: Text(band))).toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _selectedBand = val);
                },
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: FilledButton(
                  onPressed: () {
                    transport.updateConfig(
                      newCallsign: _callsignCtrl.text,
                      newBand: _selectedBand,
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Profile name updated')),
                    );
                  },
                  child: const Text('Save Name'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Card 2: Connect Nearby (No IP addresses shown!)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFF121A2B),
            borderRadius: BorderRadius.circular(18),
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
                    Icons.wifi_tethering_rounded,
                    color: transport.isHostingRelay ? const Color(0xFF10B981) : const Color(0xFF94A3B8),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Connect Nearby (Zero Internet)',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Turn on Mobile Hotspot or join the same Wi-Fi. One phone taps Start Hosting, and nearby phones tap Find Nearby People to connect by name.',
                style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: () async {
                    if (_callsignCtrl.text.trim().isNotEmpty) {
                      transport.updateConfig(newCallsign: _callsignCtrl.text.trim());
                    }
                    await transport.toggleLocalRelayHost();
                    if (mounted) {
                      _relayCtrl.text = transport.relayUrl;
                    }
                  },
                  icon: Icon(transport.isHostingRelay ? Icons.stop_circle_outlined : Icons.play_arrow_rounded),
                  label: Text(transport.isHostingRelay ? 'Stop Hosting' : 'Start Hosting for Nearby People'),
                ),
              ),
              if (transport.isHostingRelay) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0x1A10B981),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0x4D10B981)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Visible nearby as "${transport.callsign}". Friends can tap Find Nearby People to join.',
                          style: const TextStyle(fontSize: 12, color: Color(0xFFD1FAE5), fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: transport.isDiscoveringRelays ? null : transport.discoverLocalRelays,
                  icon: const Icon(Icons.radar_rounded, size: 18),
                  label: Text(transport.isDiscoveringRelays ? 'Searching Nearby...' : 'Find Nearby People'),
                ),
              ),
              if (transport.discoveredRelays.isNotEmpty) ...[
                const SizedBox(height: 12),
                ...transport.discoveredRelays.map(
                  (relay) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0C1322),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF1E293B)),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: const Color(0xFF10B981),
                          child: Text(
                            relay.name.isNotEmpty ? relay.name[0].toUpperCase() : 'P',
                            style: const TextStyle(color: Color(0xFF041F15), fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                relay.name,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                              ),
                              const Text(
                                'Nearby MeshChat host',
                                style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                              ),
                            ],
                          ),
                        ),
                        FilledButton.tonal(
                          onPressed: () {
                            _relayCtrl.text = relay.url;
                            transport.connectToDiscoveredRelay(relay);
                          },
                          child: const Text('Connect'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (transport.lastConnectionError != null && !transport.isWsConnected) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0x33F59E0B),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0x66F59E0B)),
                  ),
                  child: Text(
                    transport.lastConnectionError!,
                    style: const TextStyle(color: Color(0xFFFDE68A), fontSize: 12),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Collapsed Advanced Section (raw custom server URL tucked away cleanly)
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF121A2B),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF1E293B)),
          ),
          child: ExpansionTile(
            shape: const Border(),
            title: const Text('Advanced Connection', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            subtitle: const Text('Manual relay address (optional)', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
            childrenPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              TextField(
                controller: _relayCtrl,
                decoration: const InputDecoration(
                  labelText: 'Custom Relay URL',
                  hintText: 'ws://...',
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: OutlinedButton(
                  onPressed: () {
                    transport.updateConfig(
                      newCallsign: _callsignCtrl.text,
                      newRelayUrl: _relayCtrl.text,
                      newBand: _selectedBand,
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Connecting to custom relay...')),
                    );
                  },
                  child: const Text('Connect to Custom URL'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
