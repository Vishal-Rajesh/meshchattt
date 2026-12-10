import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'demo_store.dart';
import 'presentation.dart';

/// Device picker is shared by both flows; only the caller decides how to send.
Future<UiFile?> pickUiFile(BuildContext context, {required bool demo}) async {
  final source = demo
      ? await showModalBottomSheet<String>(
          context: context,
          showDragHandle: true,
          builder: (context) => SafeArea(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.description_outlined),
                    title: const Text('Quick attachment'),
                    subtitle: const Text('Notes.txt · Text document'),
                    onTap: () => Navigator.pop(context, 'sample'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.folder_open_outlined),
                    title: const Text('Choose from device'),
                    subtitle: const Text('Any file up to 10 MiB'),
                    onTap: () => Navigator.pop(context, 'device'),
                  ),
                ],
              ),
            ),
          ),
        )
      : 'device';
  if (source == null) return null;
  if (source == 'sample') return UiFile.sample();
  final result = await FilePicker.platform.pickFiles(withData: false);
  if (result == null) return null;
  final file = result.files.single;
  if (file.size > 10 * 1024 * 1024 || file.path == null) {
    throw const FormatException('Select a readable file up to 10 MiB.');
  }
  return UiFile(name: file.name, size: file.size, path: file.path);
}

void showUiError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        error is FormatException
            ? error.message
            : 'Could not open or share this file. Please retry.',
      ),
    ),
  );
}

class FileSummary extends StatelessWidget {
  final UiFile file;
  const FileSummary({super.key, required this.file});
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(
      Icons.insert_drive_file_outlined,
      color: mint,
      size: 30,
    ),
    title: Text(file.name, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(
      '${fileType(file.name)} · ${fileSize(file.size)}',
      style: const TextStyle(color: muted),
    ),
  );
}

class ShareFileScreen extends StatefulWidget {
  final List<ChatContact> contacts;
  final ChatContact? initialContact;
  final Future<void> Function(ChatContact, UiFile) onSend;
  const ShareFileScreen({
    super.key,
    required this.contacts,
    required this.onSend,
    this.initialContact,
  });
  @override
  State<ShareFileScreen> createState() => _ShareFileScreenState();
}

class _ShareFileScreenState extends State<ShareFileScreen> {
  ChatContact? recipient;
  UiFile? file;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    recipient = widget.initialContact;
  }

  Future<void> chooseFile() async {
    setState(() => busy = true);
    try {
      final selected = await pickUiFile(context, demo: recipient!.demo);
      if (mounted && selected != null) setState(() => file = selected);
    } catch (error) {
      if (mounted) showUiError(context, error);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> send() async {
    if (busy || file == null || recipient == null) return;
    setState(() => busy = true);
    try {
      await widget.onSend(recipient!, file!);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) showUiError(context, error);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(recipient == null ? 'Choose recipient' : 'Share a file'),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: recipient == null
              ? ListView(
                  key: const ValueKey('recipient-list'),
                  padding: const EdgeInsets.all(20),
                  children: [
                    const Text(
                      'Who are you sharing with?',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Select a person, then choose a file up to 10 MiB.',
                      style: TextStyle(color: muted, height: 1.5),
                    ),
                    const SizedBox(height: 20),
                    if (widget.contacts.isEmpty)
                      const UiEmptyState(
                        icon: Icons.person_search_outlined,
                        title: 'No recipients yet',
                        description: 'Open Connect to find people nearby.',
                      ),
                    ...widget.contacts.map(
                      (contact) => Card(
                        child: ListTile(
                          leading: ProfileAvatar(
                            name: contact.name,
                            online: contact.online,
                          ),
                          title: Text(contact.name),
                          subtitle: Text(contact.online ? 'Online' : 'Offline'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => setState(() => recipient = contact),
                        ),
                      ),
                    ),
                  ],
                )
              : ListView(
                  key: const ValueKey('file-preview'),
                  padding: const EdgeInsets.all(20),
                  children: [
                    Card(
                      child: ListTile(
                        leading: ProfileAvatar(
                          name: recipient!.name,
                          online: recipient!.online,
                        ),
                        title: Text('To ${recipient!.name}'),
                        subtitle: Text(
                          recipient!.online ? 'Online' : 'Offline',
                        ),
                        trailing: widget.initialContact == null
                            ? TextButton(
                                onPressed: busy
                                    ? null
                                    : () => setState(() {
                                        recipient = null;
                                        file = null;
                                      }),
                                child: const Text('Change'),
                              )
                            : null,
                      ),
                    ),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (file == null)
                              const UiEmptyState(
                                icon: Icons.upload_file_outlined,
                                title: 'Choose a file',
                                description:
                                    'Documents, photos and more.\nUp to 10 MB per file.',
                              ),
                            if (file != null) FileSummary(file: file!),
                            OutlinedButton.icon(
                              onPressed: busy ? null : chooseFile,
                              icon: const Icon(Icons.folder_open_outlined),
                              label: Text(
                                file == null ? 'Select file' : 'Change file',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Check the recipient and file, then tap Send file. You can follow the progress in Files.',
                      style: const TextStyle(color: muted, height: 1.5),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: busy || file == null ? null : send,
                      icon: const Icon(Icons.send_outlined),
                      label: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(busy ? 'Please wait…' : 'Send file'),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    ),
  );
}

class DemoTransferCard extends StatefulWidget {
  final DemoTransfer transfer;
  final DemoStore store;
  final bool compact;
  const DemoTransferCard({
    super.key,
    required this.transfer,
    required this.store,
    this.compact = false,
  });
  @override
  State<DemoTransferCard> createState() => _DemoTransferCardState();
}

class _DemoTransferCardState extends State<DemoTransferCard> {
  bool exporting = false;
  Future<void> save() async {
    setState(() => exporting = true);
    try {
      final transfer = widget.transfer;
      final bytes = await transfer.file.read();
      final root = await getTemporaryDirectory();
      final dir = await Directory(
        '${root.path}/meshchat-exports/demo-${transfer.id}',
      ).create(recursive: true);
      // A picker file name is display-only; never use a path supplied by it.
      final safeName = transfer.file.name.split(RegExp(r'[/\\]')).last;
      final file = await File('${dir.path}/$safeName').writeAsBytes(bytes);
      await Share.shareXFiles([XFile(file.path)], subject: transfer.file.name);
    } catch (error) {
      if (mounted) showUiError(context, error);
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.transfer;
    final active =
        t.state == DemoTransferState.sending ||
        t.state == DemoTransferState.receiving;
    final state = switch (t.state) {
      DemoTransferState.sending => 'Sending',
      DemoTransferState.receiving => 'Receiving',
      DemoTransferState.completed => 'Completed',
      DemoTransferState.failed => 'Failed',
    };
    final name = widget.store.contacts
        .firstWhere((c) => c.id == t.contactId)
        .name;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: EdgeInsets.all(widget.compact ? 12 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FileSummary(file: t.file),
            if (!widget.compact)
              Text(
                '${t.incoming ? 'From' : 'To'} $name',
                style: const TextStyle(color: muted, fontSize: 12),
              ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: t.progress,
              color: t.state == DemoTransferState.failed ? Colors.amber : mint,
              borderRadius: BorderRadius.circular(4),
            ),
            const SizedBox(height: 10),
            Text(
              '$state${active ? ' · ${(t.progress * 100).round()}%' : ''}',
              style: TextStyle(
                color: t.state == DemoTransferState.failed
                    ? Colors.amber
                    : mint,
                fontSize: 12,
              ),
            ),
            if (t.state == DemoTransferState.failed) ...[
              const SizedBox(height: 6),
              const Text(
                'Transfer interrupted. Please try again.',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              TextButton.icon(
                onPressed: () => widget.store.retry(t),
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Retry'),
              ),
            ],
            if (active)
              TextButton(
                onPressed: () => widget.store.fail(t),
                child: const Text('Cancel transfer'),
              ),
            if (t.incoming && t.state == DemoTransferState.completed)
              TextButton.icon(
                onPressed: exporting ? null : save,
                icon: const Icon(Icons.save_alt, size: 18),
                label: Text(exporting ? 'Opening…' : 'Save / share file'),
              ),
          ],
        ),
      ),
    );
  }
}

class DemoTransfersSection extends StatelessWidget {
  final DemoStore store;
  const DemoTransfersSection({super.key, required this.store});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SizedBox(height: 20),
      if (store.transfers.isEmpty)
        const UiEmptyState(
          icon: Icons.folder_open_outlined,
          title: 'No files shared yet',
          description: 'Choose a person and share your first file.',
        ),
      ...store.transfers.map(
        (transfer) => DemoTransferCard(
          key: ValueKey(transfer.id),
          transfer: transfer,
          store: store,
        ),
      ),
    ],
  );
}
