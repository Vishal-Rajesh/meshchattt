import 'package:flutter/material.dart';
import 'presentation.dart';

class DisplayNameDialog extends StatefulWidget {
  final String initialName;
  const DisplayNameDialog({super.key, required this.initialName});
  @override
  State<DisplayNameDialog> createState() => _DisplayNameDialogState();
}

class _DisplayNameDialogState extends State<DisplayNameDialog> {
  late final TextEditingController name;
  final form = GlobalKey<FormState>();
  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void save() {
    if (form.currentState!.validate()) Navigator.pop(context, name.text.trim());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Your display name'),
    content: SingleChildScrollView(
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ValueListenableBuilder(
              valueListenable: name,
              builder: (_, value, _) =>
                  ProfileAvatar(name: value.text, radius: 32),
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: name,
              maxLength: 32,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(labelText: 'Display name'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter a display name.'
                  : null,
              onFieldSubmitted: (_) => save(),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: save, child: const Text('Save')),
    ],
  );
}
