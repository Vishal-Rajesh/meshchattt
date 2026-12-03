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
          scaffoldBackgroundColor: const Color(0xFF090E1A),
          cardColor: const Color(0xFF121A2B),
          colorScheme: const ColorScheme.dark(
            primary: Color(0xFF10B981),
            onPrimary: Color(0xFF041F15),
            secondary: Color(0xFF6366F1),
            surface: Color(0xFF121A2B),
            onSurface: Color(0xFFF1F5F9),
            outline: Color(0xFF22304A),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: const Color(0xFF0C1322),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFF22304A)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFF22304A)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Color(0xFF10B981), width: 1.5),
            ),
          ),
          dividerColor: const Color(0xFF1E293B),
        ),
        home: const MeshHomeShell(),
      ),
    );
  }
}

class MeshHomeShell extends StatelessWidget {
  const MeshHomeShell({super.key});

  static const List<Widget> _screens = [
    ChatScreen(),
    FileShareScreen(),
    NodesTopologyScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final transport = context.watch<MeshTransportService>();
    final isReady = transport.isWsConnected || transport.isHostingRelay;
    final unread = transport.totalUnreadCount;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFF1E293B)),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'MeshChat',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 19, letterSpacing: -0.3),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: transport.isOfflineMode
                        ? const Color(0xFFF59E0B)
                        : (isReady ? const Color(0xFF10B981) : const Color(0xFF64748B)),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${transport.callsign} · ${transport.statusLabel}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8), fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: transport.isOfflineMode ? 'Go Online' : 'Offline Mode',
            onPressed: transport.toggleOfflineSimulation,
            icon: Icon(
              transport.isOfflineMode ? Icons.cloud_off_rounded : Icons.wifi_tethering_rounded,
              color: transport.isOfflineMode ? const Color(0xFFF59E0B) : const Color(0xFF10B981),
            ),
          ),
        ],
      ),
      body: _screens[transport.currentTabIndex],
      bottomNavigationBar: NavigationBar(
        backgroundColor: const Color(0xFF0F172A),
        indicatorColor: const Color(0x2810B981),
        selectedIndex: transport.currentTabIndex,
        onDestinationSelected: transport.setTabIndex,
        destinations: [
          NavigationDestination(
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.chat_bubble_outline_rounded),
            ),
            selectedIcon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.chat_bubble_rounded, color: Color(0xFF10B981)),
            ),
            label: 'Messages',
          ),
          const NavigationDestination(
            icon: Icon(Icons.folder_outlined),
            selectedIcon: Icon(Icons.folder_rounded, color: Color(0xFF10B981)),
            label: 'Files',
          ),
          const NavigationDestination(
            icon: Icon(Icons.people_outline_rounded),
            selectedIcon: Icon(Icons.people_rounded, color: Color(0xFF10B981)),
            label: 'People',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_input_antenna_rounded),
            selectedIcon: Icon(Icons.settings_input_antenna_rounded, color: Color(0xFF10B981)),
            label: 'Connect',
          ),
        ],
      ),
    );
  }
}
