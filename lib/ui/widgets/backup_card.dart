import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'soft_card.dart';

/// Settings card: export everything to a file you keep somewhere safe
/// (Drive, Files, email), and restore from one.
class BackupCard extends StatefulWidget {
  const BackupCard({super.key});

  @override
  State<BackupCard> createState() => _BackupCardState();
}

class _BackupCardState extends State<BackupCard> {
  bool _busy = false;

  Future<void> _export() async {
    setState(() => _busy = true);
    final store = AppScope.storeOf(context);
    try {
      final data = await store.exportAll();
      final dir = await getTemporaryDirectory();
      final name = 'plumb-backup-${DateFormat('yyyy-MM-dd').format(DateTime.now())}.json';
      final file = File(p.join(dir.path, name));
      await file.writeAsString(jsonEncode(data));
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/json')],
          subject: 'Plumb backup',
          text: 'Plumb training backup',
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final messenger = ScaffoldMessenger.of(context);
    final store = AppScope.storeOf(context);
    // Backups shared through other apps can lose the .json extension, so
    // any file is accepted and checked when read.
    final picked = await FilePicker.pickFiles(dialogTitle: 'Choose a Plumb backup');
    final path = picked.isEmpty ? null : picked.single.path;
    if (path == null || !mounted) return;

    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Replace your data?'),
        content: const Text(
          'Everything in Plumb now (logs, camera sets, routines, reports) is replaced by '
          'what is in the backup. This cannot be undone, so export first if unsure.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Replace')),
        ],
      ),
    );
    if (sure != true) return;

    setState(() => _busy = true);
    try {
      final json = jsonDecode(await File(path).readAsString());
      if (json is! Map<String, Object?>) throw const FormatException('Not a Plumb backup.');
      final rows = await store.importAll(json);
      messenger.showSnackBar(
        SnackBar(content: Text('Restored $rows records.'), behavior: SnackBarBehavior.floating),
      );
    } on FormatException catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(e.message), behavior: SnackBarBehavior.floating),
      );
    } on Exception {
      // The restore runs in one transaction, so nothing changed.
      messenger.showSnackBar(
        const SnackBar(
          content: Text('That backup could not be read. Your data is unchanged.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Backup', style: AppType.heading),
          const SizedBox(height: Space.xs),
          Text(
            'Your training is stored only on this phone. Export a backup file and keep it in '
            'Google Drive or Files. Android also backs the app up to your Google account '
            'automatically when that is switched on in the phone\'s settings.',
            style: AppType.small,
          ),
          const SizedBox(height: Space.l),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy ? null : _export,
                  icon: const Icon(Icons.ios_share_rounded),
                  label: const Text('Export'),
                ),
              ),
              const SizedBox(width: Space.m),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _import,
                  icon: const Icon(Icons.restore_rounded),
                  label: const Text('Restore'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
