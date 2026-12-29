import 'package:flutter/material.dart';
import '../core/mesh_service.dart';
import 'chat_models.dart';
import 'file_sharing.dart';
import 'presentation.dart';
import 'voice_messages.dart';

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
  for (final transfer in service.transfers.values) {
    final id = transfer['peer'] as String;
    people.putIfAbsent(
      id,
      () => ChatContact(id: id, name: displayName(transfer['sender'])),
    );
  }
  return people.values.toList();
}

List<Map<String, dynamic>> directHistory(MeshService service, String id) =>
    (service.messages
          .where(
            (m) =>
                (m['from'] == id && m['to'] == service.identity.id) ||
                (m['from'] == service.identity.id && m['to'] == id),
          )
          .toList()
        ..addAll(
          service.transfers.values
              .where((t) => t['peer'] == id)
              .map(
                (t) => <String, dynamic>{
                  'id': t['id'],
                  'body': t['kind'] == 'voice' ? 'Voice message' : t['name'],
                  'attachment': t,
                  'from': t['incoming'] == true ? id : service.identity.id,
                  'to': t['incoming'] == true ? service.identity.id : id,
                  'time': t['time'] ?? 0,
                  'status': t['status'],
                },
              ),
        ))
      ..sort((a, b) => (a['time'] as int).compareTo(b['time'] as int));

/// Discovery belongs in Nearby; the inbox contains actual conversations only.
List<ChatContact> conversationContacts(MeshService service) {
  final contacts = nearbyContacts(
    service,
  ).where((contact) => directHistory(service, contact.id).isNotEmpty).toList();
  contacts.sort(
    (a, b) => (directHistory(service, b.id).last['time'] as int).compareTo(
      directHistory(service, a.id).last['time'] as int,
    ),
  );
  return contacts;
}

class DirectMessagesPanel extends StatelessWidget {
  final MeshService service;
  final VoidCallback onFindPeople;
  final Map<String, int> readCounts;
  final ValueChanged<ChatContact> onOpen;
  const DirectMessagesPanel({
    super.key,
    required this.service,
    required this.onFindPeople,
    required this.readCounts,
    required this.onOpen,
  });

  Widget contactTile(ChatContact contact) {
    final history = directHistory(service, contact.id);
    final last = history.isEmpty ? null : history.last;
    final preview = last?['body'] as String? ?? '';
    final time = last == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(last['time']);
    final incoming = history
        .where((m) => m['from'] != service.identity.id)
        .length;
    final unread = (incoming - (readCounts[contact.id] ?? 0)).clamp(
      0,
      incoming,
    );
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
                        color: unread > 0 ? ink : muted,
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
                            color: Colors.white,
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
    final nearby = conversationContacts(service);
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      children: [
        if (nearby.isNotEmpty) ...[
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
        ],
        if (nearby.isEmpty) ...[
          const UiEmptyState(
            icon: Icons.chat_bubble_outline_rounded,
            title: 'Your first hello starts here',
            description:
                'Connect with someone nearby to start chatting.\nYour conversations will appear here.',
          ),
          FilledButton.icon(
            onPressed: onFindPeople,
            icon: const Icon(Icons.add_comment_outlined),
            label: const Text('Start a conversation'),
          ),
        ] else ...[
          Row(
            children: [
              const Expanded(
                child: Text(
                  'MESSAGES',
                  style: TextStyle(
                    color: mint,
                    fontSize: 11,
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: onFindPeople,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New chat'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...nearby.map(contactTile),
        ],
      ],
    );
  }
}

class ConversationScreen extends StatefulWidget {
  final ChatContact contact;
  final MeshService service;
  final VoidCallback onShowFiles;
  const ConversationScreen({
    super.key,
    required this.contact,
    required this.service,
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
    updates = widget.service;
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
      await widget.service.sendText(widget.contact.id, text);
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
            await widget.service.offerFile(
              contact.id,
              file.name,
              await file.read(),
            );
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

  Future<void> recordVoice() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: panel,
      builder: (_) => VoiceRecorderSheet(
        onSend: (bytes, duration) async {
          await widget.service.offerFile(
            widget.contact.id,
            'Voice-${DateTime.now().millisecondsSinceEpoch}.m4a',
            bytes,
            voiceDurationMs: duration,
          );
          latest();
        },
      ),
    );
  }

  Widget voiceTransfer(Map<String, dynamic> transfer) => VoiceTransferNote(
    key: ValueKey(transfer['id']),
    service: widget.service,
    transfer: transfer,
  );

  Widget bubble({
    required String body,
    required bool mine,
    required DateTime time,
    required String status,
    Map<String, dynamic>? transfer,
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
        color: mine ? accentSurface : panel,
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (transfer != null && transfer['kind'] == 'voice')
            voiceTransfer(transfer),
          if (transfer != null && transfer['kind'] != 'voice')
            InkWell(
              onTap: () {
                Navigator.pop(context);
                widget.onShowFiles();
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.insert_drive_file_outlined, color: mint),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          transfer['name'] as String,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${transfer['status']} · View in Files',
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (body.isNotEmpty && transfer == null)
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
    final name = displayName(peer?['name'], fallback: contact.name);
    final online = peer?['online'] == true;
    final realMessages = directHistory(widget.service, contact.id);
    final count = realMessages.length;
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
                if (!widget.service.secureDm || peer?['trusted'] != true)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      widget.service.secureDm
                          ? 'Verify this person in Nearby before sending privately.'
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
                            final m = realMessages[i];
                            return bubble(
                              body: m['body'],
                              mine: m['from'] == widget.service.identity.id,
                              time: DateTime.fromMillisecondsSinceEpoch(
                                m['time'],
                              ),
                              status: m['status'],
                              transfer: m['attachment'],
                            );
                          },
                        ),
                ),
                Container(
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: panel,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: line),
                  ),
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
                      PrimaryIconButton(
                        tooltip: composer.text.trim().isEmpty
                            ? 'Record voice message'
                            : 'Send message',
                        onPressed: sending
                            ? null
                            : composer.text.trim().isEmpty
                            ? recordVoice
                            : send,
                        icon: composer.text.trim().isEmpty
                            ? Icons.mic_none_rounded
                            : Icons.arrow_upward_rounded,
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
