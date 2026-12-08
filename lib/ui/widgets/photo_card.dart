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
import 'soft_card.dart';

/// Progress photos for one day: take or pick one, see the day's photos, and
/// tap to scroll back through every photo by date. Photos stay on the phone.
class PhotoCard extends StatefulWidget {
  const PhotoCard({super.key, required this.day});

  /// Midnight of the day shown.
  final DateTime day;

  @override
  State<PhotoCard> createState() => _PhotoCardState();
}

class _PhotoCardState extends State<PhotoCard> {
  List<DayPhoto> _photos = const [];
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _load();
    }
  }

  @override
  void didUpdateWidget(PhotoCard old) {
    super.didUpdateWidget(old);
    if (old.day != widget.day) _load();
  }

  Future<void> _load() async {
    final photos = await AppScope.storeOf(context).photos(day: widget.day);
    if (mounted) setState(() => _photos = photos);
  }

  Future<void> _add() async {
    final source = await showModalBottomSheet<ImageSource>(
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
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: Text('Take a photo', style: AppType.bodyStrong),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text('Choose from gallery', style: AppType.bodyStrong),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null || !mounted) return;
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
    await store.addPhoto(widget.day, file.path);
    await _load();
  }

  Future<void> _open(DayPhoto photo) async {
    final all = await AppScope.storeOf(context).photos();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PhotoViewerScreen(
          photos: all,
          initial: all.indexWhere((x) => x.id == photo.id).clamp(0, all.length - 1),
        ),
      ),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Progress photo', style: AppType.heading)),
              TextButton.icon(
                onPressed: _add,
                icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                label: const Text('Add'),
              ),
            ],
          ),
          if (_photos.isEmpty)
            Text(
              'Take one in the same spot and light every week or so; looking back shows changes '
              'the mirror misses. Photos stay on this phone.',
              style: AppType.small,
            )
          else
            SizedBox(
              height: 120,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _photos.length,
                separatorBuilder: (_, _) => const SizedBox(width: Space.s),
                itemBuilder: (context, i) => GestureDetector(
                  onTap: () => _open(_photos[i]),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(Radii.inner),
                    child: Image.file(
                      File(_photos[i].path),
                      width: 90,
                      height: 120,
                      fit: BoxFit.cover,
                      cacheWidth: 270,
                      errorBuilder: (_, _, _) => Container(
                        width: 90,
                        color: Palette.inset,
                        child: Icon(Icons.broken_image_outlined, color: Palette.graphite),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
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
