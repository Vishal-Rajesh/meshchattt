import 'package:flutter/material.dart';
import '../core/mesh_service.dart';
import 'demo_store.dart';
import 'file_sharing.dart';
import 'presentation.dart';

List<ChatContact> nearbyContacts(MeshService service) {
  final people = <String, ChatContact>{};
  for (final peer in service.peers.values) {
    people[peer['id']] = ChatContact(
      id: peer['id'],
      name: displayName(peer['name']),
      online: peer['online'] == true,
    );
  }
  // Retain conversations even when a peer is no longer in the discovery list.
  for (final message in service.messages) {
    if ((message['to'] as String).startsWith('#')) continue;
    final mine = message['from'] == service.identity.id;
    final id = (mine ? message['to'] : message['from']) as String;
    people.putIfAbsent(
      id,
      () => ChatContact(
        id: id,
        name: mine ? 'Nearby person' : displayName(message['name']),
      ),
    );
  }
  return people.values.toList();
}

List<Map<String, dynamic>> directHistory(MeshService service, String id) =>
    service.messages
        .where(
          (m) =>
              (m['from'] == id && m['to'] == service.identity.id) ||
              (m['from'] == service.identity.id && m['to'] == id),
        )
        .toList();

class DirectMessagesPanel extends StatelessWidget {
  final MeshService service;
  final DemoStore demo;
  final Map<String, int> readCounts;
  final ValueChanged<ChatContact> onOpen;
  const DirectMessagesPanel({
    super.key,
    required this.service,
    required this.demo,
    required this.readCounts,
    required this.onOpen,
  });

  Widget contactTile(ChatContact contact) {
    final history = contact.demo ? demo.messages(contact.id) : null;
    final real = contact.demo ? null : directHistory(service, contact.id);
    final hasMessages = contact.demo ? history!.isNotEmpty : real!.isNotEmpty;
    final last = contact.demo && hasMessages ? history!.last : null;
    final lastReal = !contact.demo && hasMessages ? real!.last : null;
    final preview = last != null
        ? last.attachment?.file.name ?? last.body
        : lastReal?['body'] as String? ?? 'Say hello. Start a conversation.';
    final time =
        last?.time ??
        (lastReal == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(lastReal['time']));
    final incoming =
        real?.where((m) => m['from'] != service.identity.id).length ?? 0;
    final unread = contact.demo
        ? demo.unread[contact.id] ?? 0
        : (incoming - (readCounts[contact.id] ?? 0)).clamp(0, incoming);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => onOpen(contact),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              ProfileAvatar(name: contact.name, online: contact.online),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      contact.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: unread > 0 ? Colors.white : muted,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      contact.online ? 'Online' : 'Offline',
                      style: const TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (time != null)
                    Text(
                      clockLabel(time),
                      style: const TextStyle(fontSize: 11, color: muted),
                    ),
                  if (unread > 0) ...[
                    const SizedBox(height: 8),
                    Semantics(
                      label: '$unread unread messages',
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: mint,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '$unread',
                          style: const TextStyle(
                            color: ink,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nearby = nearbyContacts(service);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      children: [
        const Text(
          'Stay close. Stay connected.',
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.w700,
            letterSpacing: -.7,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Your conversations, one person at a time.',
          style: TextStyle(color: muted, height: 1.5),
        ),
        const SizedBox(height: 22),
        if (nearby.isNotEmpty) ...[
          const Text(
            'NEARBY CONTACTS',
            style: TextStyle(
              color: mint,
              fontSize: 11,
              letterSpacing: 1.5,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          ...nearby.map(contactTile),
        ],
        const SizedBox(height: 8),
        const Text(
          'MESSAGES',
          style: TextStyle(
            color: mint,
            fontSize: 11,
            letterSpacing: 1.5,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        ...demo.contacts.map(contactTile),
      ],
    );
  }
}

class ConversationScreen extends StatefulWidget {
  final ChatContact contact;
  final MeshService service;
  final DemoStore demo;
  final VoidCallback onShowFiles;
  const ConversationScreen({
    super.key,
    required this.contact,
    required this.service,
    required this.demo,
    required this.onShowFiles,
  });
  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  final composer = TextEditingController();
  final scroll = ScrollController();
  bool sending = false;
  late final Listenable updates;
  @override
  void initState() {
    super.initState();
    updates = Listenable.merge([widget.service, widget.demo]);
    updates.addListener(changed);
  }

  void changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    updates.removeListener(changed);
    composer.dispose();
    scroll.dispose();
    super.dispose();
  }

  void latest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && scroll.hasClients) {
        scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> send() async {
    if (sending || composer.text.trim().isEmpty) return;
    final text = composer.text.trim();
    setState(() => sending = true);
    try {
      if (widget.contact.demo) {
        widget.demo.send(widget.contact.id, text);
      } else {
        await widget.service.sendText(widget.contact.id, text);
      }
      composer.clear();
      latest();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is FormatException
                  ? error.message
                  : 'Could not send the message. Please retry.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> attach() async {
    final sent = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ShareFileScreen(
          contacts: [widget.contact],
          initialContact: widget.contact,
          onSend: (contact, file) async {
            if (contact.demo) {
              widget.demo.attach(contact.id, file);
            } else {
              await widget.service.offerFile(
                contact.id,
                file.name,
                await file.read(),
              );
            }
          },
        ),
      ),
    );
    if (!mounted || sent != true) return;
    latest();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('File added. Track progress in Files.')),
    );
  }

  Widget bubble({
    required String body,
    required bool mine,
    required DateTime time,
    required String status,
    DemoTransfer? attachment,
  }) => Align(
    alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width > 520
            ? 420
            : MediaQuery.sizeOf(context).width * .84,
      ),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: mine ? const Color(0xff24483d) : panel,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (attachment != null)
            DemoTransferCard(
              transfer: attachment,
              store: widget.demo,
              compact: true,
            ),
          if (body.isNotEmpty)
            SelectableText(body, style: const TextStyle(height: 1.45)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 5,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                clockLabel(time),
                style: const TextStyle(color: muted, fontSize: 10),
              ),
              if (mine) ...[
                Icon(
                  status.contains('received') ? Icons.done_all : Icons.check,
                  size: 14,
                  color: mint,
                ),
                Text(
                  status,
                  style: const TextStyle(color: muted, fontSize: 10),
                ),
              ],
            ],
          ),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final contact = widget.contact;
    final peer = widget.service.peers[contact.id];
    final name = contact.demo
        ? contact.name
        : displayName(peer?['name'], fallback: contact.name);
    final online = contact.demo ? contact.online : peer?['online'] == true;
    final demoMessages = widget.demo.messages(contact.id);
    final realMessages = directHistory(widget.service, contact.id);
    final count = contact.demo ? demoMessages.length : realMessages.length;
    final transfers = widget.service.transfers.values
        .where((t) => t['peer'] == contact.id)
        .toList();
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            ProfileAvatar(name: name, online: online, radius: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    online ? 'Online' : 'Offline',
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'View file transfers',
            onPressed: () {
              Navigator.pop(context);
              widget.onShowFiles();
            },
            icon: const Icon(Icons.folder_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              children: [
                if (!contact.demo)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      widget.service.secureDm
                          ? 'Only approved contacts can message you privately.'
                          : 'Messages in this chat are not encrypted.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: muted, fontSize: 11),
                    ),
                  ),
                Expanded(
                  child: count == 0
                      ? const SingleChildScrollView(
                          child: UiEmptyState(
                            icon: Icons.waving_hand_outlined,
                            title: 'Start with a hello',
                            description:
                                'Send a message or share a file\nto begin this conversation.',
                          ),
                        )
                      : ListView.builder(
                          controller: scroll,
                          reverse: true,
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                          itemCount: count,
                          itemBuilder: (_, index) {
                            final i = count - index - 1;
                            if (contact.demo) {
                              final m = demoMessages[i];
                              return bubble(
                                body: m.body,
                                mine: m.mine,
                                time: m.time,
                                status: 'Sent',
                                attachment: m.attachment,
                              );
                            }
                            final m = realMessages[i];
                            return bubble(
                              body: m['body'],
                              mine: m['from'] == widget.service.identity.id,
                              time: DateTime.fromMillisecondsSinceEpoch(
                                m['time'],
                              ),
                              status: m['status'],
                            );
                          },
                        ),
                ),
                if (!contact.demo && transfers.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        widget.onShowFiles();
                      },
                      icon: const Icon(Icons.insert_drive_file_outlined),
                      label: Text(
                        '${transfers.length} file transfer(s) · View in Files',
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 12, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      IconButton(
                        tooltip: 'Attach file',
                        onPressed: sending ? null : attach,
                        icon: const Icon(Icons.attach_file),
                      ),
                      Expanded(
                        child: TextField(
                          controller: composer,
                          minLines: 1,
                          maxLines: 5,
                          maxLength: 4096,
                          textCapitalization: TextCapitalization.sentences,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            hintText: 'Write a message…',
                            counterText: '',
                            contentPadding: EdgeInsets.all(14),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        tooltip: 'Send message',
                        onPressed: sending || composer.text.trim().isEmpty
                            ? null
                            : send,
                        icon: const Icon(Icons.arrow_upward),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
