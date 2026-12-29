import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'core/mesh_service.dart';
import 'core/protocol.dart';
import 'core/repository.dart';
import 'ui/chat_models.dart';
import 'ui/direct_messages.dart';
import 'ui/file_sharing.dart';
import 'ui/presentation.dart';
import 'ui/profile.dart';

export 'ui/presentation.dart' show ink, panel, mint, muted;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MeshApp());
}

class MeshApp extends StatelessWidget {
  const MeshApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'MeshChat',
    debugShowCheckedModeBanner: false,
    theme: meshLightTheme,
    home: const Bootstrap(),
  );
}

class Bootstrap extends StatefulWidget {
  const Bootstrap({super.key});
  @override
  State<Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<Bootstrap> {
  MeshService? service;
  String? failure;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final s = MeshService(await Repository.mobile(dir));
      await s.init();
      // Export cache is disposable and never included in backup.
      final cache = Directory(
        '${(await getTemporaryDirectory()).path}/meshchat-exports',
      );
      if (await cache.exists()) await cache.delete(recursive: true);
      if (mounted) setState(() => service = s);
    } catch (_) {
      if (mounted) {
        setState(
          () => failure =
              'Unable to open protected local storage. Free device storage and restart. Existing data has not been reset.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (service != null) {
      return ListenableBuilder(
        listenable: service!,
        builder: (context, _) => ScreenTransition(
          transitionKey: service!.identitySet,
          child: service!.identitySet
              ? Home(service: service!)
              : IdentitySetup(service: service!),
        ),
      );
    }
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: failure == null
              ? const CircularProgressIndicator()
              : Text(failure!),
        ),
      ),
    );
  }
}

class IdentitySetup extends StatefulWidget {
  final MeshService service;
  final VoidCallback? onComplete;
  const IdentitySetup({super.key, required this.service, this.onComplete});
  @override
  State<IdentitySetup> createState() => _IdentitySetupState();
}

class _IdentitySetupState extends State<IdentitySetup> {
  final name = TextEditingController();
  bool saving = false;
  String? error;

  Future<void> save() async {
    if (saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.service.settings(name: name.text);
      if (mounted) widget.onComplete?.call();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException
              ? e.message.toString()
              : 'Could not save your name. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: accentSurface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: mint.withValues(alpha: .18)),
                  ),
                  child: const Icon(Icons.hub_outlined, size: 36, color: mint),
                ),
                const SizedBox(height: 30),
                const Text(
                  'WELCOME TO MESHCHAT',
                  style: TextStyle(
                    color: mint,
                    fontSize: 11,
                    letterSpacing: 2,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Good conversations.\nCloser to you.',
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -1.2,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'A local space for messages, voice notes and files. Start with the name people will know you by.',
                  style: TextStyle(color: muted, height: 1.6),
                ),
                const SizedBox(height: 32),
                ValueListenableBuilder(
                  valueListenable: name,
                  builder: (_, value, _) => Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: accentSurface,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: line),
                    ),
                    child: Row(
                      children: [
                        ProfileAvatar(name: value.text, radius: 30),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            value.text.trim().isEmpty
                                ? 'Your nearby profile'
                                : value.text.trim(),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: name,
                  maxLength: 32,
                  enabled: !saving,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => save(),
                  decoration: InputDecoration(
                    labelText: 'Your display name',
                    hintText: 'e.g. Alex',
                    prefixIcon: const Icon(Icons.person_outline_rounded),
                    errorText: error,
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: saving ? null : save,
                    child: Padding(
                      padding: const EdgeInsets.all(15),
                      child: Text(saving ? 'Saving…' : 'Continue to MeshChat'),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'No account needed.\nYou can change your name in Settings anytime.',
                  style: TextStyle(color: muted, fontSize: 12, height: 1.7),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class Home extends StatefulWidget {
  final MeshService service;
  const Home({super.key, required this.service});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  MeshService get s => widget.service;
  int tab = 0;
  bool showBroadcast = false;
  final readCounts = <String, int>{};
  String target = '#LongFast';
  bool busy = false, scanning = false;
  List<String> relays = [];
  Timer? discoveryExpiry;
  final composer = TextEditingController();
  final ip = TextEditingController(text: '192.168.43.1');
  final port = TextEditingController(text: '3000');
  final scroll = ScrollController();
  final addresses = <String>[];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    s.addListener(changed);
    unawaited(loadAddresses());
  }

  Future<void> loadAddresses() async {
    try {
      for (final n in await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      )) {
        for (final a in n.addresses) {
          addresses.add(a.address);
        }
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  void changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(s.tick());
    if (state == AppLifecycleState.paused) unawaited(s.persist());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    s.removeListener(changed);
    discoveryExpiry?.cancel();
    composer.dispose();
    ip.dispose();
    port.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (e) {
      final text = e is FormatException
          ? e.message
          : e is PlatformException
          ? e.message ?? 'Radio unavailable'
          : e is SocketException
          ? ([48, 98, 10048].contains(e.osError?.errorCode)
                ? 'Relay port is already in use. Stop the other relay app on this phone and retry.'
                : 'Local connection failed. Check the IP, shared Wi-Fi, and whether the relay is running, then retry.')
          : 'Operation failed. Check the connection and available device storage, then retry.';
      s.fail(text.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> confirm(
    String title,
    String body, {
    String action = 'Continue',
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(body)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;
  Widget tag(String text, [Color color = mint]) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
    ),
  );
  Widget title(String eyebrow, String heading, String description) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow,
          style: const TextStyle(
            color: mint,
            fontSize: 11,
            letterSpacing: 2.2,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          heading,
          style: const TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w700,
            letterSpacing: -1,
          ),
        ),
        const SizedBox(height: 8),
        Text(description, style: const TextStyle(color: muted, height: 1.5)),
      ],
    ),
  );
  Widget box(Widget child) => Card(
    child: Padding(padding: const EdgeInsets.all(18), child: child),
  );
  Widget advanced(String heading, Widget child) => Card(
    child: ExpansionTile(
      title: Text(heading),
      children: [Padding(padding: const EdgeInsets.all(18), child: child)],
    ),
  );
  Widget empty(IconData icon, String heading, String body) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: mint.withValues(alpha: .08),
          ),
          child: Icon(icon, size: 42, color: mint),
        ),
        const SizedBox(height: 22),
        Text(
          heading,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        Text(
          body,
          textAlign: TextAlign.center,
          style: const TextStyle(color: muted, height: 1.6),
        ),
      ],
    ),
  );
  Widget action(String text, IconData icon, Future<void> Function() callback) =>
      FilledButton.tonalIcon(
        onPressed: busy ? null : () => run(callback),
        icon: Icon(icon, size: 18),
        label: Text(text),
      );

  Future<void> openConversation(ChatContact contact) async {
    readCounts[contact.id] = directHistory(
      s,
      contact.id,
    ).where((m) => m['from'] != s.identity.id).length;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => ConversationScreen(
          contact: contact,
          service: s,
          onShowFiles: () => setState(() => tab = 3),
        ),
      ),
    );
    if (!mounted) return;
    readCounts[contact.id] = directHistory(
      s,
      contact.id,
    ).where((m) => m['from'] != s.identity.id).length;
    setState(() {});
  }

  Future<void> shareFile({bool fromBroadcast = false}) async {
    final sent = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ShareFileScreen(
          contacts: nearbyContacts(s)
              .where((c) => c.online && s.peers[c.id]?['blocked'] != true)
              .toList(),
          fromBroadcast: fromBroadcast,
          onConnect: () {
            Navigator.pop(context);
            setState(() => tab = 2);
          },
          onSend: (contact, file) async {
            await s.offerFile(contact.id, file.name, await file.read());
          },
        ),
      ),
    );
    if (mounted && sent == true) {
      setState(() => tab = 3);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('File added. Track its progress below.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: accentSurface,
              border: Border.all(color: mint.withValues(alpha: .16)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.hub_outlined, color: mint),
          ),
          const SizedBox(width: 11),
          const Flexible(
            child: Text(
              'meshchat',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: -.7),
            ),
          ),
          const SizedBox(width: 10),
          tag('LOCAL'),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Connection controls',
          onPressed: () => setState(() => tab = 2),
          icon: Icon(
            s.connected || s.hosting ? Icons.wifi : Icons.wifi_off,
            color: s.connected || s.hosting ? mint : muted,
          ),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: accentSurface,
                  border: Border.all(color: line),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.circle,
                      size: 7,
                      color: s.connected || s.hosting ? mint : warning,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        s.connected || s.hosting
                            ? 'Connected to nearby devices'
                            : 'Connect to chat with people nearby',
                        style: const TextStyle(fontSize: 12, color: muted),
                      ),
                    ),
                    if (s.pending.isNotEmpty)
                      Text(
                        '${s.pending.length} waiting to send',
                        style: const TextStyle(fontSize: 11, color: muted),
                      ),
                  ],
                ),
              ),
              if (s.error != null)
                MaterialBanner(
                  content: Text(s.error!, style: const TextStyle(fontSize: 12)),
                  actions: [
                    TextButton(
                      onPressed: () => setState(() => s.error = null),
                      child: const Text('Dismiss'),
                    ),
                  ],
                ),
              if (busy) const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: ScreenTransition(
                  transitionKey: tab,
                  animateOnMount: false,
                  child: switch (tab) {
                    0 => Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          child: SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<bool>(
                              segments: const [
                                ButtonSegment(
                                  value: false,
                                  label: Text('Direct Messages'),
                                ),
                                ButtonSegment(
                                  value: true,
                                  label: Text('Broadcast'),
                                ),
                              ],
                              showSelectedIcon: false,
                              selected: {showBroadcast},
                              onSelectionChanged: (value) =>
                                  setState(() => showBroadcast = value.single),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: ScreenTransition(
                            transitionKey: showBroadcast,
                            animateOnMount: false,
                            child: showBroadcast
                                ? chat()
                                : DirectMessagesPanel(
                                    service: s,
                                    onFindPeople: () => setState(
                                      () => tab = s.peers.isEmpty ? 2 : 1,
                                    ),
                                    readCounts: readCounts,
                                    onOpen: openConversation,
                                  ),
                          ),
                        ),
                      ],
                    ),
                    1 => nodes(),
                    2 => radio(),
                    3 => files(),
                    _ => settings(),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: (i) => setState(() => tab = i),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.chat_bubble_outline),
          selectedIcon: AccentIcon(Icons.chat_bubble),
          label: 'Chat',
        ),
        NavigationDestination(
          icon: Icon(Icons.people_outline),
          selectedIcon: AccentIcon(Icons.people),
          label: 'Nearby',
        ),
        NavigationDestination(
          icon: Icon(Icons.wifi_tethering),
          selectedIcon: AccentIcon(Icons.wifi_tethering),
          label: 'Connect',
        ),
        NavigationDestination(
          icon: Icon(Icons.folder_outlined),
          selectedIcon: AccentIcon(Icons.folder),
          label: 'Files',
        ),
        NavigationDestination(
          icon: Icon(Icons.tune),
          selectedIcon: AccentIcon(Icons.tune),
          label: 'Settings',
        ),
      ],
    ),
  );
  String channelName(String id) => switch (id) {
    '#LongFast' => 'Everyone nearby',
    '#FieldOps' => 'Group updates',
    _ => 'Urgent updates',
  };

  Widget chat() {
    final visible = s.messages.where((m) => m['to'] == target).toList();
    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
            children: [
              DropdownButtonFormField<String>(
                initialValue: target,
                key: ValueKey(target),
                isExpanded: true,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.campaign_outlined),
                  labelText: 'Broadcast channel',
                  contentPadding: EdgeInsets.all(14),
                ),
                items: channels
                    .map(
                      (id) => DropdownMenuItem(
                        value: id,
                        child: Text(channelName(id)),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => target = value);
                },
              ),
              const SizedBox(height: 14),
              const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.public_outlined, size: 14, color: muted),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Public channel · visible to people on this network.',
                      style: TextStyle(color: muted, fontSize: 11, height: 1.5),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (visible.isEmpty)
                const UiEmptyState(
                  icon: Icons.forum_outlined,
                  title: 'Start a conversation nearby',
                  description:
                      'Send a hello or an update to everyone\non this channel. Your messages appear here.',
                ),
              for (final message in visible)
                Align(
                  alignment: message['from'] == s.identity.id
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * .82,
                    ),
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: message['from'] == s.identity.id
                          ? accentSurface
                          : panel,
                      border: Border.all(color: line),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (message['from'] != s.identity.id) ...[
                          Text(
                            displayName(message['name']),
                            style: const TextStyle(
                              color: mint,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 6),
                        ],
                        SelectableText(
                          message['body'],
                          style: const TextStyle(height: 1.45),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${clockLabel(DateTime.fromMillisecondsSinceEpoch(message['time']))} · ${message['status']}',
                          style: const TextStyle(color: muted, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 12, 12),
          child: ValueListenableBuilder(
            valueListenable: composer,
            builder: (_, value, _) => Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'Share a file',
                  onPressed: busy ? null : () => shareFile(fromBroadcast: true),
                  icon: const Icon(Icons.attach_file),
                ),
                Expanded(
                  child: TextField(
                    controller: composer,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 4096,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'Write a message…',
                      counterText: '',
                      contentPadding: EdgeInsets.all(14),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                PrimaryIconButton(
                  tooltip: 'Send message',
                  icon: Icons.arrow_upward_rounded,
                  onPressed: busy || value.text.trim().isEmpty
                      ? null
                      : () => run(() async {
                          await s.sendText(target, composer.text);
                          composer.clear();
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (scroll.hasClients) {
                              scroll.animateTo(
                                scroll.position.maxScrollExtent,
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeOut,
                              );
                            }
                          });
                        }),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget nodes() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      title(
        'YOUR LOCAL NETWORK',
        'People nearby',
        'Find people to chat with or share a file. Use Connect to find nearby devices.',
      ),
      if (s.peers.isEmpty) ...[
        empty(
          Icons.radar,
          'Your network starts here',
          'Connect with someone nearby to start a conversation.',
        ),
        FilledButton.icon(
          onPressed: () => setState(() => tab = 2),
          icon: const Icon(Icons.radar),
          label: const Text('Find people nearby'),
        ),
      ],
      ...s.peers.values.map(
        (p) => box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ProfileAvatar(
                    name: displayName(p['name']),
                    online: p['online'] == true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName(p['name']),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${p['method']} · ${p['online'] ? 'online' : 'offline'}',
                          style: const TextStyle(color: muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  tag(
                    p['blocked'] == true
                        ? 'BLOCKED'
                        : p['trusted'] == true
                        ? 'VERIFIED'
                        : 'UNVERIFIED',
                    p['trusted'] == true ? mint : warning,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: () => openConversation(
                      ChatContact(
                        id: p['id'],
                        name: displayName(p['name']),
                        online: p['online'] == true,
                      ),
                    ),
                    icon: const Icon(Icons.chat_outlined, size: 17),
                    label: const Text('Message'),
                  ),
                  TextButton.icon(
                    onPressed: () => verify(p),
                    icon: const Icon(Icons.fingerprint, size: 17),
                    label: const Text('Verify identity'),
                  ),
                  if (p['trusted'] == true)
                    TextButton(
                      onPressed: () => run(() => s.trust(p['id'], false)),
                      child: const Text('Remove trust'),
                    ),
                  TextButton(
                    onPressed: () => run(
                      () =>
                          s.trust(p['id'], false, block: p['blocked'] != true),
                    ),
                    child: Text(p['blocked'] == true ? 'Unblock' : 'Block'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ],
  );
  Future<void> verify(Json p) async {
    final fingerprint = digest('${p['key']}:${p['xkey']}'.codeUnits);
    final own = digest(
      '${s.identity.publicKey}:${s.identity.exchangeKey}'.codeUnits,
    );
    if (await confirm(
      'Compare identity fingerprints',
      'Compare these on both phones over a trusted channel. Display names alone do not prove identity.\n\n${p['name']} combined fingerprint:\n$fingerprint\n\nYour combined fingerprint:\n$own\n\nApprove only if both match the other phone. A changed exchange key removes trust.',
      action: 'Fingerprints match',
    )) {
      await run(() => s.trust(p['id'], true));
    }
  }

  Widget radio() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      title(
        'OFFLINE BY DESIGN',
        'Connect nearby',
        'Use the same Wi-Fi or hotspot to find people nearby. No internet needed.',
      ),
      box(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.wifi, color: mint),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Hotspot / local Wi-Fi',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Connect both phones to the same Wi-Fi or hotspot. Start a connection on one phone, then find it on the other.',
              style: TextStyle(color: muted, height: 1.5),
            ),
            if (addresses.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SelectableText(
                  'This phone: ${addresses.join(' · ')}\nRelay port: 3000',
                  style: const TextStyle(color: mint, fontSize: 12),
                ),
              ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                action(
                  s.hosting ? 'Stop connection' : 'Start connection',
                  s.hosting ? Icons.stop : Icons.play_arrow,
                  () async {
                    if (s.hosting) {
                      if (await confirm(
                        'Stop relay?',
                        'Connected peers will lose this route. Valid queued text stays on this phone and expires after 24 hours.',
                        action: 'Stop relay',
                      )) {
                        await s.lan.stop();
                      }
                    } else {
                      await s.lan.host();
                    }
                  },
                ),
                action('Android settings', Icons.settings_outlined, () async {
                  await s.radio?.call('settings');
                }),
                action(
                  scanning ? 'Searching…' : 'Find nearby devices',
                  Icons.radar,
                  () async {
                    setState(() {
                      scanning = true;
                      relays.clear();
                    });
                    try {
                      await s.radio?.call('multicast');
                      relays = await s.lan.discover();
                      discoveryExpiry?.cancel();
                      discoveryExpiry = Timer(
                        Duration(seconds: s.peerTimeout),
                        () {
                          if (mounted) setState(() => relays.clear());
                        },
                      );
                      if (relays.isEmpty) {
                        s.fail(
                          'No relay found. Check the shared network, start a host, or enter its IP below.',
                        );
                      }
                    } finally {
                      if (mounted) setState(() => scanning = false);
                    }
                  },
                ),
              ],
            ),
            ...relays.map(
              (address) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.router_outlined),
                title: Text(address),
                trailing: const Icon(Icons.arrow_forward),
                onTap: () => run(() async {
                  final parts = address.split(':');
                  await s.lan.connect(parts[0], int.parse(parts[1]));
                }),
              ),
            ),
            const SizedBox(height: 12),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text(
                'Connect manually',
                style: TextStyle(fontSize: 14),
              ),
              subtitle: const Text(
                'For connection details provided by another person',
                style: TextStyle(fontSize: 12),
              ),
              children: [
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: ip,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Local IP address',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: port,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Port'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    action('Join connection', Icons.link, () async {
                      await s.lan.connect(
                        ip.text.trim(),
                        int.tryParse(port.text) ?? 0,
                      );
                    }),
                    if (s.connected)
                      action('Disconnect', Icons.link_off, () async {
                        await s.lan.stop();
                        await s.radio?.call('stop');
                      }),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
      advanced(
        'Bluetooth',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Bluetooth peer links',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            const Text(
              'Pair your phones in Android settings. On one phone, tap Listen for peers. On the other, choose it from Paired phones.',
              style: TextStyle(color: muted, height: 1.5),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              children: [
                action('Listen for peers', Icons.bluetooth, () async {
                  await radioExplanation(false);
                  await s.radio?.call('btListen');
                }),
                action('Paired phones', Icons.devices, () async {
                  await radioExplanation(false);
                  final devices = await s.radio?.call('btPeers');
                  for (final d in devices ?? []) {
                    s.onRadio({
                      'type': 'device',
                      ...Map<String, dynamic>.from(d),
                    });
                  }
                }),
                action('Scan BLE', Icons.radar, () async {
                  await radioExplanation(false);
                  s.radioDevices.removeWhere((d) => d['mode'] == 'BLE');
                  await s.radio?.call('bleScan');
                }),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'BLE scans show radio devices; a BLE connection alone does not provide MeshChat data transport.',
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ],
        ),
      ),
      advanced(
        'Wi-Fi Direct',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Wi-Fi Direct',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            const Text(
              'Connect two phones directly without a router. Create a group on one phone and find it from the other.',
              style: TextStyle(color: muted, height: 1.5),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              children: [
                action('Create group', Icons.add_link, () async {
                  await radioExplanation(true);
                  await s.radio?.call('p2pCreate');
                  await s.lan.host();
                }),
                action('Find devices', Icons.search, () async {
                  await radioExplanation(true);
                  s.radioDevices.removeWhere(
                    (d) => d['mode'] == 'Wi-Fi Direct',
                  );
                  await s.radio?.call('p2pDiscover');
                }),
              ],
            ),
          ],
        ),
      ),
      ...s.radioDevices.map(
        (d) => box(
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(d['name'] ?? 'Radio device'),
            subtitle: Text(
              '${d['mode']} · ${d['address']}${d['rssi'] != null ? '\nSignal: ${d['rssi']} dBm (not distance)' : ''}',
            ),
            trailing: const Icon(Icons.add_link),
            onTap: () => run(() async {
              final method = d['mode'] == 'Wi-Fi Direct'
                  ? 'p2pConnect'
                  : d['mode'] == 'BLE'
                  ? 'bleConnect'
                  : 'btConnect';
              await s.radio?.call(method, {'address': d['address']});
            }),
          ),
        ),
      ),
    ],
  );
  Future<void> radioExplanation(bool wifi) async {
    final ok = await confirm(
      wifi ? 'Nearby Wi-Fi access' : 'Nearby Bluetooth access',
      wifi
          ? 'Android requires nearby Wi-Fi access. Older Android versions also require Location permission; some devices need Location services enabled for discovery. No location is collected or transmitted.'
          : 'Android requires nearby device access to find and connect to phones. Older Android versions require Location access for scanning. LAN messaging works without Bluetooth access.',
      action: 'Continue',
    );
    if (!ok) throw const FormatException('Radio operation cancelled');
  }

  Widget files() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      title(
        'DEVICE TO DEVICE',
        'File exchange',
        'Choose a person and share a photo, document or other file. Up to 10 MB per file.',
      ),
      FilledButton.icon(
        onPressed: busy ? null : shareFile,
        icon: const Icon(Icons.add),
        label: const Text('Share a file'),
      ),
      const SizedBox(height: 24),
      if (s.transfers.isNotEmpty)
        const Text(
          'Recent transfers',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
      const SizedBox(height: 12),
      if (s.transfers.isEmpty)
        empty(
          Icons.folder_copy_outlined,
          'No files shared yet',
          'Choose Share a file, or tap the paperclip\nin a direct conversation to get started.',
        ),
      ...s.transfers.values.toList().reversed.map(
        (t) => box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.insert_drive_file_outlined,
                    color: mint,
                    size: 30,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      t['name'],
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  tag(t['incoming'] ? 'INCOMING' : 'OUTGOING'),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '${fileType(t['name'])} · ${fileSize(t['size'])} · ${displayName(t['sender'] ?? s.peers[t['peer']]?['name'])}',
                style: const TextStyle(color: muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: (t['progress'] as num).toDouble(),
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(height: 10),
              Text(
                t['status'],
                style: TextStyle(
                  color: t['status'] == 'Verified' ? mint : muted,
                ),
              ),
              if (t['status'] == 'Awaiting your approval')
                Wrap(
                  spacing: 8,
                  children: [
                    action(
                      'Accept file',
                      Icons.check,
                      () => s.approveFile(t['id'], true),
                    ),
                    action(
                      'Reject',
                      Icons.close,
                      () => s.approveFile(t['id'], false),
                    ),
                  ],
                ),
              if ([
                'Receiving',
                'Sending',
                'Awaiting approval',
                'Awaiting verification',
              ].contains(t['status']))
                TextButton(
                  onPressed: () => run(() => s.cancelFile(t['id'])),
                  child: const Text('Cancel transfer'),
                ),
              if (t['status'] == 'Verified' && t['incoming'])
                TextButton.icon(
                  icon: const Icon(Icons.ios_share),
                  label: const Text('Save / share file'),
                  onPressed: () => run(() async {
                    final bytes = await s.exportFile(t['id']);
                    final dir = Directory(
                      '${(await getTemporaryDirectory()).path}/meshchat-exports/${t['id']}',
                    );
                    await dir.create(recursive: true);
                    final file = File('${dir.path}/${t['name']}');
                    await file.writeAsBytes(bytes);
                    await Share.shareXFiles([
                      XFile(file.path),
                    ], subject: t['name']);
                  }),
                ),
              const SizedBox(height: 6),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text(
                  'File details',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
                children: [
                  SelectableText(
                    'SHA-256 ${t['hash']}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9,
                      color: muted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ],
  );
  Widget settings() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      title(
        'YOUR DEVICE, YOUR RULES',
        'Settings',
        'Your profile and app preferences.',
      ),
      box(
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: ProfileAvatar(name: s.identity.name),
          title: Text(s.identity.name),
          subtitle: const Text('Tap to change your name'),
          trailing: const Icon(Icons.edit_outlined),
          onTap: () async {
            final result = await showDialog<String>(
              context: context,
              builder: (_) => DisplayNameDialog(initialName: s.identity.name),
            );
            if (result != null) await run(() => s.settings(name: result));
          },
        ),
      ),
      box(
        const ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.help_outline, color: mint),
          title: Text('Getting started'),
          subtitle: Text(
            'Open a chat to message someone. Use Broadcast for everyone nearby, or Files to share a file.',
          ),
        ),
      ),
      advanced(
        'Advanced settings',
        Column(
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Private direct messages'),
              subtitle: const Text(
                'Require approved contacts for private messages.',
              ),
              value: s.secureDm,
              onChanged: (v) async {
                if (v ||
                    await confirm(
                      'Turn off private messaging?',
                      'Direct messages and files will be readable to the relay and nearby network observers. Channels always use plaintext.',
                      action: 'Enable plaintext',
                    )) {
                  await run(() => s.settings(secure: v));
                }
              },
            ),
            const Divider(),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Participate as a relay'),
              subtitle: const Text(
                'Forward bounded packets. Bluetooth origins require approved contacts. Uses battery while app is open.',
              ),
              value: s.relayEnabled,
              onChanged: (v) => run(() => s.settings(relay: v)),
            ),
            const Divider(),
            Row(
              children: [
                const Expanded(child: Text('Message hop budget')),
                tag('${s.hopLimit} hops'),
              ],
            ),
            Slider(
              value: s.hopLimit.toDouble(),
              min: 1,
              max: 7,
              divisions: 6,
              label: '${s.hopLimit}',
              onChanged: (v) => run(() => s.settings(hops: v.round())),
            ),
            const Divider(),
            Row(
              children: [
                const Expanded(child: Text('Discovery expiry')),
                tag('${s.peerTimeout} seconds'),
              ],
            ),
            Slider(
              value: s.peerTimeout.toDouble(),
              min: 15,
              max: 120,
              divisions: 7,
              label: '${s.peerTimeout} seconds',
              onChanged: (v) => run(() => s.settings(staleTimeout: v.round())),
            ),
          ],
        ),
      ),
      box(
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Storage', style: TextStyle(fontWeight: FontWeight.bold)),
            SizedBox(height: 10),
            Text(
              'Your chats and files stay on this phone. Keep MeshChat open while sending or receiving. Messages waiting to send expire after 24 hours.',
              style: TextStyle(color: muted, height: 1.5),
            ),
            SizedBox(height: 10),
            Text(
              'Urgent updates is a chat channel, not an emergency service.',
              style: TextStyle(color: warning, fontSize: 12),
            ),
          ],
        ),
      ),
      advanced(
        'Technical details',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Local diagnostics',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (s.diagnostics.isEmpty)
              const Text(
                'No diagnostic events. Message contents and keys are excluded.',
                style: TextStyle(color: muted),
              ),
            ...s.diagnostics
                .take(15)
                .map(
                  (e) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      e,
                      style: const TextStyle(color: muted, fontSize: 11),
                    ),
                  ),
                ),
          ],
        ),
      ),
      OutlinedButton.icon(
        onPressed: () async {
          if (await confirm(
            'Clear local history and queues?',
            'Deletes messages, queued packets, transfer records and received files from this phone. Identity and contacts remain. This cannot erase remote copies or exported files.',
            action: 'Clear local data',
          )) {
            await run(s.clearHistory);
          }
        },
        icon: const Icon(Icons.delete_outline),
        label: const Text('Clear chat history'),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Text(
          'MeshChat 1.0 · Android\nBuilt for nearby connections.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: muted),
        ),
      ),
    ],
  );
}
