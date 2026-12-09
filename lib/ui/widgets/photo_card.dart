import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../app.dart';
import '../../data/workout_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// A small round button for today's progress photo: a thumbnail once there
/// is one, a camera otherwise. Tap to add a photo or look back through all of
/// them by date. Photos stay on the phone.
class PhotoButton extends StatefulWidget {
  const PhotoButton({super.key});

  @override
  State<PhotoButton> createState() => _PhotoButtonState();
}

class _PhotoButtonState extends State<PhotoButton> {
  List<DayPhoto> _today = const [];
  int _count = 0;
  bool _loaded = false;

  DateTime get _day {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _load();
    }
  }

  Future<void> _load() async {
    final store = AppScope.storeOf(context);
    final today = await store.photos(day: _day);
    final all = await store.photos();
    if (mounted) {
      setState(() {
        _today = today;
        _count = all.length;
      });
    }
  }

  Future<void> _menu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Palette.chalk,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.m),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.s),
                child: Text(
                  'Progress photo · ${DateFormat('d MMMM').format(_day)}',
                  style: AppType.heading,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: Text('Take a photo', style: AppType.bodyStrong),
                onTap: () => Navigator.pop(context, 'camera'),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text('Choose from gallery', style: AppType.bodyStrong),
                onTap: () => Navigator.pop(context, 'gallery'),
              ),
              if (_count > 0)
                ListTile(
                  leading: const Icon(Icons.collections_outlined),
                  title: Text('Look back ($_count)', style: AppType.bodyStrong),
                  subtitle: Text('Every photo, by date', style: AppType.small),
                  onTap: () => Navigator.pop(context, 'view'),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'view') return _view();
    await _add(choice == 'camera' ? ImageSource.camera : ImageSource.gallery);
  }

  Future<void> _add(ImageSource source) async {
    final store = AppScope.storeOf(context);
    final picked = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 85);
    if (picked == null) return;
    // Keep a copy in the app's own folder, so it stays even if the original
    // is deleted from the gallery.
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'photos'));
    await dir.create(recursive: true);
    final file = await File(
      picked.path,
    ).copy(p.join(dir.path, '${DateTime.now().millisecondsSinceEpoch}${p.extension(picked.path)}'));
    await store.addPhoto(_day, file.path);
    await _load();
  }

  Future<void> _view() async {
    final all = await AppScope.storeOf(context).photos();
    if (!mounted || all.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PhotoViewerScreen(photos: all, initial: all.length - 1),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final thumb = _today.isEmpty ? null : _today.last;
    return Tooltip(
      message: 'Progress photo',
      child: InkWell(
        onTap: _menu,
        customBorder: const CircleBorder(),
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Palette.surface,
            border: thumb == null ? null : Border.all(color: Palette.accent, width: 2),
          ),
          clipBehavior: Clip.antiAlias,
          child: thumb == null
              ? Icon(Icons.add_a_photo_outlined, size: 20, color: Palette.slate)
              : Image.file(File(thumb.path), fit: BoxFit.cover, cacheWidth: 144),
        ),
      ),
    );
  }
}

/// All progress photos, oldest to newest: swipe to look back, with each
/// photo's date. Delete removes the photo from the app.
class PhotoViewerScreen extends StatefulWidget {
  const PhotoViewerScreen({super.key, required this.photos, required this.initial});
  final List<DayPhoto> photos;
  final int initial;

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen> {
  late final List<DayPhoto> _photos = [...widget.photos];
  late final _pages = PageController(initialPage: widget.initial);
  late int _index = widget.initial;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final photo = _photos[_index];
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this photo?'),
        content: const Text('It is removed from Plumb and cannot be brought back.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await AppScope.storeOf(context).deletePhoto(photo.id);
    try {
      await File(photo.path).delete();
    } on FileSystemException {
      // Already gone.
    }
    if (!mounted) return;
    if (_photos.length == 1) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _photos.removeAt(_index);
      _index = _index.clamp(0, _photos.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photos[_index];
    return Scaffold(
      backgroundColor: Fixed.slate,
      appBar: AppBar(
        backgroundColor: Fixed.slate,
        foregroundColor: Fixed.chalk,
        title: Text(
          '${DateFormat('EEEE d MMMM yyyy').format(photo.day)}  ·  ${_index + 1} of ${_photos.length}',
          style: AppType.bodyStrong.copyWith(color: Fixed.chalk),
        ),
        actions: [
          IconButton(
            onPressed: _delete,
            icon: const Icon(Icons.delete_outline_rounded),
            tooltip: 'Delete photo',
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pages,
        itemCount: _photos.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (context, i) => InteractiveViewer(
          child: Center(
            child: Image.file(
              File(_photos[i].path),
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => Text(
                'This photo could not be opened.',
                style: AppType.body.copyWith(color: Fixed.chalk),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
