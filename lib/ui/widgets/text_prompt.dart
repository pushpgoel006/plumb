import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Asks for one line of text (or a number). Returns the trimmed text, or null
/// when cancelled.
///
/// The dialog owns its text controller and disposes it only when the dialog
/// itself is gone. Disposing it as soon as [showDialog] returns breaks the
/// text field while the dialog is still animating closed.
Future<String?> showTextPrompt(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
  String? helper,
  bool number = false,
  String confirm = 'Save',
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _TextPrompt(
      title: title,
      label: label,
      initial: initial,
      helper: helper,
      number: number,
      confirm: confirm,
    ),
  );
}

class _TextPrompt extends StatefulWidget {
  const _TextPrompt({
    required this.title,
    required this.label,
    required this.initial,
    required this.helper,
    required this.number,
    required this.confirm,
  });

  final String title;
  final String label;
  final String initial;
  final String? helper;
  final bool number;
  final String confirm;

  @override
  State<_TextPrompt> createState() => _TextPromptState();
}

class _TextPromptState extends State<_TextPrompt> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_controller.text.trim());

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        onSubmitted: (_) => _submit(),
        keyboardType: widget.number ? const TextInputType.numberWithOptions(decimal: true) : null,
        textCapitalization: widget.number ? TextCapitalization.none : TextCapitalization.sentences,
        inputFormatters: widget.number
            ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]
            : null,
        decoration: InputDecoration(labelText: widget.label, helperText: widget.helper),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        TextButton(onPressed: _submit, child: Text(widget.confirm)),
      ],
    );
  }
}
