import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'chat_models.dart';
import 'presentation.dart';

/// Opens the device picker; cancellation keeps the current draft.
Future<UiFile?> pickUiFile() async {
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
  final bool fromBroadcast;
  final VoidCallback? onConnect;
  const ShareFileScreen({
    super.key,
    required this.contacts,
    required this.onSend,
    this.initialContact,
    this.fromBroadcast = false,
    this.onConnect,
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
      final selected = await pickUiFile();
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
                    if (widget.fromBroadcast) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        margin: const EdgeInsets.only(bottom: 24),
                        decoration: BoxDecoration(
                          color: accentSurface,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Text(
                          'Files are shared directly, not broadcast. Choose one person to send your file to.',
                          style: TextStyle(height: 1.5),
                        ),
                      ),
                    ],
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
                        title: 'No one connected yet',
                        description:
                            'Connect with someone nearby, then come back to share a file.',
                      ),
                    if (widget.contacts.isEmpty && widget.onConnect != null)
                      FilledButton.icon(
                        onPressed: widget.onConnect,
                        icon: const Icon(Icons.radar),
                        label: const Text('Find people nearby'),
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
