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
  String _selectedBand = '915 MHz (US)';

  @override
  void initState() {
    super.initState();
    final transport = context.read<MeshTransportService>();
    _callsignCtrl = TextEditingController(text: transport.callsign);
    _relayCtrl = TextEditingController(text: transport.relayUrl);
    _selectedBand = transport.ismBand;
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
        const Text('Node & Radio Configuration', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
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
          items: const [
            DropdownMenuItem(value: '915 MHz (US)', child: Text('915 MHz (US)')),
            DropdownMenuItem(value: '868 MHz (EU)', child: Text('868 MHz (EU)')),
            DropdownMenuItem(value: '433 MHz (Asia/EU)', child: Text('433 MHz (Asia/EU)')),
          ],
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
            child: const Text('Save Configuration'),
          ),
        ),
      ],
    );
  }
}
