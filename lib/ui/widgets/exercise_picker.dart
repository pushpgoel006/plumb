import 'package:flutter/material.dart';

import '../../gym/gym_catalog.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// Full-height sheet to pick one exercise from the catalog, with search.
Future<GymExercise?> pickExercise(BuildContext context) => showModalBottomSheet<GymExercise>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Palette.chalk,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
  ),
  builder: (_) => const _Picker(),
);

class _Picker extends StatefulWidget {
  const _Picker();

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toLowerCase();
    final matches = [
      for (final e in gymExercises)
        if (q.isEmpty ||
            e.name.toLowerCase().contains(q) ||
            e.primary.any((m) => m.label.toLowerCase().contains(q)))
          e,
    ];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.gutter, Space.m, Space.s, Space.s),
            child: Row(
              children: [
                Expanded(child: Text('Add exercise', style: AppType.title)),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.gutter),
            child: TextField(
              controller: _search,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              style: AppType.body,
              decoration: InputDecoration(
                hintText: 'Search by name or muscle',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: Palette.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(Radii.control),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(height: Space.s),
          Expanded(
            child: ListView.builder(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(Space.s, 0, Space.s, Space.xl),
              itemCount: matches.length,
              itemBuilder: (context, i) {
                final e = matches[i];
                final header = q.isEmpty && (i == 0 || matches[i - 1].category != e.category);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (header)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(Space.l, Space.l, 0, Space.xs),
                        child: Text(e.category.label, style: AppType.small),
                      ),
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(Radii.inner),
                      ),
                      title: Text(e.name, style: AppType.bodyStrong),
                      subtitle: Text(
                        '${e.equipment.label}. ${e.primary.map((m) => m.label).join(', ')}',
                        style: AppType.small.copyWith(fontSize: 12),
                      ),
                      trailing: const Icon(Icons.add_circle_outline_rounded),
                      onTap: () => Navigator.of(context).pop(e),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
