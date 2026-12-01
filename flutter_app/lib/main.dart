import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'services/mesh_transport_service.dart';
import 'services/hybrid_file_service.dart';
import 'screens/chat_screen.dart';
import 'screens/file_share_screen.dart';
import 'screens/nodes_topology_screen.dart';
import 'screens/settings_screen.dart';

void main() {
  runApp(const MeshChatFlutterApp());
}

class MeshChatFlutterApp extends StatelessWidget {
  const MeshChatFlutterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => HybridFileService()),
        ChangeNotifierProxyProvider<HybridFileService, MeshTransportService>(
          create: (_) => MeshTransportService(),
          update: (_, fileService, transport) {
            final svc = transport ?? MeshTransportService();
            svc.onFileEvent = (event) {
              if (event['type'] == 'file:manifest') {
                fileService.handleIncomingManifest(event);
              } else if (event['type'] == 'file:chunk') {
                fileService.handleIncomingChunk(event);
              }
            };
            return svc;
          },
        ),
      ],
      child: MaterialApp(
        title: 'MeshChat',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF090D16),
          colorScheme: const ColorScheme.dark(
            primary: Color(0xFF10B981),
            secondary: Color(0xFF6366F1),
            surface: Color(0xFF111827),
          ),
        ),
        home: const MeshHomeShell(),
      ),
    );
  }
}

class MeshHomeShell extends StatefulWidget {
  const MeshHomeShell({super.key});

  @override
  State<MeshHomeShell> createState() => _MeshHomeShellState();
}

class _MeshHomeShellState extends State<MeshHomeShell> {
  int _selectedIndex = 0;

  static const List<Widget> _screens = [
    ChatScreen(),
    FileShareScreen(),
    NodesTopologyScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final transport = context.watch<MeshTransportService>();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF111827),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('MeshChat', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            Text(
              '${transport.callsign} · ${transport.isWsConnected ? "Relay Online" : "Local Radio"} · ${transport.ismBand}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: transport.isOfflineMode ? 'Go Online' : 'Simulate Offline',
            onPressed: transport.toggleOfflineSimulation,
            icon: Icon(
              transport.isOfflineMode ? Icons.cloud_off : Icons.sensors,
              color: transport.isOfflineMode ? const Color(0xFFF59E0B) : const Color(0xFF10B981),
            ),
          ),
        ],
      ),
      body: _screens[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        backgroundColor: const Color(0xFF111827),
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: 'Chats'),
          NavigationDestination(icon: Icon(Icons.folder_shared_outlined), selectedIcon: Icon(Icons.folder_shared), label: 'Files'),
          NavigationDestination(icon: Icon(Icons.hub_outlined), selectedIcon: Icon(Icons.hub), label: 'Nodes'),
          NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune), label: 'Radio'),
        ],
      ),
    );
  }
}
