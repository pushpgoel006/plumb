import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app.dart';
import '../../diet/diet_log.dart';
import '../../diet/food_catalog.dart';
import '../../ai/ai_settings.dart';
import '../../ai/coach_ai.dart' show CoachUnavailable;
import '../../ai/meal_parser.dart';
import '../../diet/open_food_facts.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/soft_card.dart';
import '../widgets/text_prompt.dart';
import '../widgets/voice_sheet.dart';
import 'barcode_scan_screen.dart';

/// Search the food list and add foods to one meal. Stays open so several
/// foods can be added; pops true if anything was added.
class AddFoodScreen extends StatefulWidget {
  const AddFoodScreen({super.key, required this.meal, required this.day});

  final Meal meal;

  /// The day being logged (midnight).
  final DateTime day;

  @override
  State<AddFoodScreen> createState() => _AddFoodScreenState();
}

class _AddFoodScreenState extends State<AddFoodScreen> {
  final _query = TextEditingController();
  FoodCatalog? _catalog;
  Map<String, int> _usage = const {};
  List<FoodItem> _custom = const [];
  List<FoodLogEntry> _recent = const [];
  List<SavedMeal> _saved = const [];
  int _added = 0;
  double _addedKcal = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_catalog == null) _load();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final store = AppScope.storeOf(context);
    final catalog = await FoodCatalog.load();
    final usage = await store.foodUsage();
    final custom = await store.customFoods();
    final recent = await store.recentFoods();
    final saved = await store.savedMeals();
    if (!mounted) return;
    setState(() {
      _catalog = catalog;
      _usage = usage;
      _custom = custom;
      _recent = recent;
      _saved = saved;
    });
  }

  /// Logged now when adding to today (the diet day, 4 AM to 4 AM), or at
  /// midday when filling in another day.
  DateTime get _at {
    final d = widget.day;
    return d == dietToday() ? DateTime.now() : DateTime(d.year, d.month, d.day, 12);
  }

  Future<void> _added1(FoodLogEntry e) async {
    await AppScope.storeOf(context).addFood(e);
    if (!mounted) return;
    setState(() {
      _added++;
      _addedKcal += e.kcal;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Added ${e.name}: ${e.kcal.round()} kcal, ${_g(e.protein)} protein'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _pick(FoodItem food) async {
    final entry = await showModalBottomSheet<FoodLogEntry>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Palette.chalk,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
      ),
      builder: (_) => _PortionSheet(food: food, meal: widget.meal, at: _at),
    );
    if (entry != null) await _added1(entry);
  }

  /// "2 rotis, a bowl of dal and curd": the AI finds the foods, the numbers
  /// come from the food list, and you confirm before anything is added.
  Future<void> _describe(FoodCatalog catalog) async {
    final entries = await showModalBottomSheet<List<FoodLogEntry>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Palette.chalk,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
      ),
      builder: (_) => _DescribeMealSheet(
        catalog: catalog,
        usage: _usage,
        custom: _custom,
        meal: widget.meal,
        at: _at,
      ),
    );
    for (final e in entries ?? const <FoodLogEntry>[]) {
      if (!mounted) return;
      await _added1(e);
    }
  }

  /// Logs a recent entry again with the same amount.
  Future<void> _again(FoodLogEntry e) => _added1(
    FoodLogEntry(
      at: _at,
      meal: widget.meal,
      foodId: e.foodId,
      name: e.name,
      amountText: e.amountText,
      kcal: e.kcal,
      protein: e.protein,
    ),
  );

  Future<void> _addSaved(SavedMeal m) async {
    for (final e in m.items) {
      await AppScope.storeOf(context).addFood(e.copyWith(at: _at, meal: widget.meal));
    }
    if (!mounted) return;
    setState(() {
      _added += m.items.length;
      _addedKcal += m.kcal;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Added ${m.name}: ${m.kcal.round()} kcal, ${_g(m.protein)} protein'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _scan() async {
    final code = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (_) => const BarcodeScanScreen()));
    if (code == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(content: Text('Looking it up…')));
    try {
      final found = await lookUpBarcode(code);
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
      if (found == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Not on Open Food Facts. Add it from the label instead.')),
        );
      }
      await _newFood(scanned: found);
    } on FoodLookupFailed catch (e) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  /// Packaged foods from Open Food Facts; picking one opens the own-food
  /// sheet filled in, like a barcode scan.
  Future<void> _searchOnline(String query) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(const SnackBar(content: Text('Searching Open Food Facts…')));
    final List<ScannedFood> found;
    try {
      found = await searchOpenFoodFacts(query);
    } on FoodLookupFailed catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    messenger.hideCurrentSnackBar();
    if (!mounted) return;
    if (found.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text('Nothing found online for "$query".')));
      return;
    }
    final picked = await showModalBottomSheet<ScannedFood>(
      context: context,
      backgroundColor: Palette.chalk,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
      ),
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: Space.m),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.s),
                child: Text('From Open Food Facts', style: AppType.heading),
              ),
              for (final f in found)
                ListTile(
                  title: Text(f.name, style: AppType.bodyStrong),
                  subtitle: Text(
                    'per 100 g: ${f.kcal100.round()} kcal · '
                    '${macros(f.protein100, f.carbs100, f.fat100)}',
                    style: AppType.small,
                  ),
                  onTap: () => Navigator.pop(context, f),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) await _newFood(scanned: picked);
  }

  Future<void> _newFood({ScannedFood? scanned}) async {
    final food = await showModalBottomSheet<FoodItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Palette.chalk,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
      ),
      builder: (_) => _CustomFoodSheet(initialName: _query.text.trim(), scanned: scanned),
    );
    if (food == null || !mounted) return;
    setState(() => _custom = [food, ..._custom]);
    await _pick(food);
  }

  @override
  Widget build(BuildContext context) {
    final catalog = _catalog;
    final q = _query.text.trim();
    final results = catalog?.search(q, usage: _usage, custom: _custom) ?? const <FoodItem>[];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_added > 0);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('Add to ${widget.meal.label.toLowerCase()}'),
          actions: [
            IconButton(
              tooltip: 'Scan a barcode',
              onPressed: _scan,
              icon: const Icon(Icons.qr_code_scanner_rounded),
            ),
            if (_added > 0)
              Padding(
                padding: const EdgeInsets.only(right: Space.s),
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text('Done ($_added, ${_addedKcal.round()} kcal)'),
                ),
              ),
          ],
        ),
        body: catalog == null
            ? Center(child: CircularProgressIndicator(color: Palette.accent))
            : ListView(
                padding: const EdgeInsets.fromLTRB(Space.gutter, Space.s, Space.gutter, Space.xxl),
                children: [
                  TextField(
                    controller: _query,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    style: AppType.body,
                    decoration: InputDecoration(
                      hintText: 'Search ${catalog.builtIn.length} foods: dal, roti, paneer…',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: q.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () => setState(_query.clear),
                              icon: const Icon(Icons.close_rounded),
                              tooltip: 'Clear',
                            ),
                      filled: true,
                      fillColor: Palette.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(Radii.control),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  if (q.isEmpty && groqKey.value != null) ...[
                    const SizedBox(height: Space.s),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => _describe(catalog),
                        icon: Icon(Icons.auto_awesome_rounded, size: 18, color: Palette.accent2),
                        label: const Text('Describe what you ate'),
                      ),
                    ),
                  ],
                  if (q.isEmpty && _saved.isNotEmpty) ...[
                    _label('Saved meals'),
                    for (final m in _saved)
                      _Row(
                        title: m.name,
                        subtitle:
                            '${m.items.length} foods · ${m.kcal.round()} kcal · '
                            '${_g(m.protein)} protein',
                        icon: Icons.bookmark_rounded,
                        onTap: () => _addSaved(m),
                      ),
                  ],
                  if (q.isEmpty && _recent.isNotEmpty) ...[
                    _label('Recent · tap to add the same again'),
                    for (final e in _recent)
                      _Row(
                        title: e.name,
                        subtitle:
                            '${cleanUnit(e.amountText)} · ${e.kcal.round()} kcal · '
                            '${macros(e.protein, e.carbs, e.fat)}',
                        icon: Icons.history_rounded,
                        onTap: () => _again(e),
                      ),
                  ],
                  _label(q.isEmpty ? 'Common foods' : '${results.length} found'),
                  for (final f in results)
                    _Row(
                      title: f.name,
                      subtitle:
                          '${f.unitText} · ${f.kcal.round()} kcal · ${f.macroText}'
                          '${f.source == FoodSource.typical ? ' · typical values' : ''}',
                      icon: f.source == FoodSource.yours ? Icons.person_rounded : null,
                      onTap: () => _pick(f),
                    ),
                  if (q.length >= 3) ...[
                    const SizedBox(height: Space.l),
                    OutlinedButton.icon(
                      onPressed: () => _searchOnline(q),
                      icon: const Icon(Icons.travel_explore_rounded),
                      label: Text('Search packaged foods online for "$q"'),
                    ),
                  ],
                  const SizedBox(height: Space.s),
                  OutlinedButton.icon(
                    onPressed: _newFood,
                    icon: const Icon(Icons.add_rounded),
                    label: Text(q.isEmpty ? 'Add your own food' : 'Not here? Add "$q" yourself'),
                  ),
                  const SizedBox(height: Space.m),
                  Text(
                    'Food data: Indian Nutrient Databank (2024), USDA FoodData Central (SR Legacy '
                    'and FNDDS) and Open Food Facts. '
                    'Indian dishes are logged by serving.',
                    style: AppType.small.copyWith(fontSize: 11),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
      ),
    );
  }

  static Widget _label(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.xs, Space.l, 0, Space.s),
    child: Text(
      text.toUpperCase(),
      style: AppType.small.copyWith(
        fontSize: 11,
        letterSpacing: 0.8,
        fontWeight: FontWeight.w700,
        color: Palette.graphite,
      ),
    ),
  );
}

String _g(double protein) =>
    protein >= 10 ? '${protein.round()} g' : '${protein.toStringAsFixed(1)} g';

class _Row extends StatelessWidget {
  const _Row({required this.title, required this.subtitle, required this.onTap, this.icon});
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.s),
      child: SoftCard(
        onTap: onTap,
        radius: Radii.inner,
        padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.m, Space.m),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: Palette.accent),
              const SizedBox(width: Space.m),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppType.bodyStrong),
                  Text(subtitle, style: AppType.small.copyWith(fontSize: 12)),
                ],
              ),
            ),
            Icon(Icons.add_circle_outline_rounded, color: Palette.graphite),
          ],
        ),
      ),
    );
  }
}

/// How much: servings (½ steps) or grams when the food has a weight.
class _PortionSheet extends StatefulWidget {
  const _PortionSheet({required this.food, required this.meal, required this.at});
  final FoodItem food;
  final Meal meal;
  final DateTime at;

  @override
  State<_PortionSheet> createState() => _PortionSheetState();
}

class _PortionSheetState extends State<_PortionSheet> {
  bool _grams = false;
  late final _amount = TextEditingController(text: '1');

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  double? get _value {
    final v = double.tryParse(_amount.text.trim().replaceAll(',', '.'));
    return v == null || v <= 0 ? null : v;
  }

  void _step(int dir) {
    final v = _value ?? 0;
    final step = _grams ? 10.0 : 0.5;
    final next = (v + dir * step).clamp(step, _grams ? 2000.0 : 20.0);
    _amount.text = next == next.roundToDouble() ? '${next.round()}' : next.toStringAsFixed(1);
    setState(() {});
  }

  void _setGrams(bool grams) {
    if (grams == _grams) return;
    final f = widget.food;
    final v = _value ?? 1;
    // Keep the same amount of food when switching.
    if (grams) {
      _amount.text = '${(v * f.grams!).round()}';
    } else {
      // Nearest half serving, at least half.
      final servings = ((v / f.grams! * 2).round() / 2).clamp(0.5, 40.0);
      _amount.text = servings == servings.roundToDouble()
          ? '${servings.round()}'
          : servings.toStringAsFixed(1);
    }
    setState(() => _grams = grams);
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.food;
    final v = _value;
    final entry = v == null
        ? null
        : FoodLogEntry.of(f, at: widget.at, meal: widget.meal, amount: v, grams: _grams ? v : null);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.l, Space.gutter, Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(f.name, style: AppType.title),
            const SizedBox(height: Space.xs),
            Text(
              '${f.unitText}: ${f.kcal.round()} kcal, ${_g(f.protein)} protein. ${f.source.label}.',
              style: AppType.small,
            ),
            const SizedBox(height: Space.l),
            if (f.byGrams) ...[
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                    value: false,
                    label: Text(f.unitText.replaceFirst(RegExp(r'^1 '), '')),
                  ),
                  const ButtonSegment(value: true, label: Text('Grams')),
                ],
                selected: {_grams},
                showSelectedIcon: false,
                onSelectionChanged: (s) => _setGrams(s.single),
              ),
              const SizedBox(height: Space.m),
            ],
            Row(
              children: [
                IconButton.filledTonal(
                  onPressed: () => _step(-1),
                  icon: const Icon(Icons.remove_rounded),
                  tooltip: 'Less',
                ),
                const SizedBox(width: Space.m),
                Expanded(
                  child: TextField(
                    controller: _amount,
                    onChanged: (_) => setState(() {}),
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      LengthLimitingTextInputFormatter(6),
                    ],
                    style: AppType.figure,
                    decoration: InputDecoration(
                      suffixText: _grams ? 'g' : f.unitText.replaceFirst(RegExp(r'^1 '), ''),
                      filled: true,
                      fillColor: Palette.surface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(Radii.inner),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: Space.m),
                IconButton.filledTonal(
                  onPressed: () => _step(1),
                  icon: const Icon(Icons.add_rounded),
                  tooltip: 'More',
                ),
              ],
            ),
            const SizedBox(height: Space.l),
            Text(
              entry == null
                  ? 'Enter an amount.'
                  : '${entry.kcal.round()} kcal  ·  ${_g(entry.protein)} protein',
              textAlign: TextAlign.center,
              style: AppType.heading,
            ),
            const SizedBox(height: Space.l),
            FilledButton(
              onPressed: entry == null ? null : () => Navigator.of(context).pop(entry),
              child: Text('Add to ${widget.meal.label.toLowerCase()}'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A food that isn't in the list, from its pack label.
class _CustomFoodSheet extends StatefulWidget {
  const _CustomFoodSheet({required this.initialName, this.scanned});
  final String initialName;

  /// Filled in from a barcode scan, when there was one.
  final ScannedFood? scanned;

  @override
  State<_CustomFoodSheet> createState() => _CustomFoodSheetState();
}

class _CustomFoodSheetState extends State<_CustomFoodSheet> {
  late final ScannedFood? _s = widget.scanned;
  late final double? _g = _s?.servingGrams;
  late final _name = TextEditingController(text: _s?.name ?? widget.initialName);
  late final _unit = TextEditingController(
    text: _s == null ? '1 serving' : (_g == null ? '100 g' : '1 serving (${_fmt(_g)} g)'),
  );
  late final _kcal = TextEditingController(
    text: _s == null ? '' : _fmt(_s.kcal100 * (_g ?? 100) / 100),
  );
  late final _protein = TextEditingController(
    text: _s == null ? '' : _fmt(_s.protein100 * (_g ?? 100) / 100),
  );
  late final _grams = TextEditingController(text: _s == null ? '' : _fmt(_g ?? 100));
  late final _carbs = TextEditingController(
    text: _s?.carbs100 == null ? '' : _fmt(_s!.carbs100! * (_g ?? 100) / 100),
  );
  late final _fat = TextEditingController(
    text: _s?.fat100 == null ? '' : _fmt(_s!.fat100! * (_g ?? 100) / 100),
  );

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_name, _unit, _kcal, _protein, _grams, _carbs, _fat]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _n(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.'));

  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      _unit.text.trim().isNotEmpty &&
      (_n(_kcal) ?? -1) >= 0 &&
      (_n(_protein) ?? -1) >= 0;

  Future<void> _save() async {
    if (!_valid || _saving) return;
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    final unit = _unit.text.trim().replaceFirst(RegExp(r'^1\s+'), '');
    final food = await AppScope.storeOf(context).addCustomFood(
      name: _name.text.trim(),
      unit: unit,
      kcal: _n(_kcal)!,
      protein: _n(_protein)!,
      grams: _n(_grams),
      carbs: _n(_carbs),
      fat: _n(_fat),
    );
    navigator.pop(food);
  }

  @override
  Widget build(BuildContext context) {
    Widget field(TextEditingController c, String label, {bool number = false}) => Padding(
      padding: const EdgeInsets.only(bottom: Space.m),
      child: TextField(
        controller: c,
        onChanged: (_) => setState(() {}),
        keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : null,
        textCapitalization: number ? TextCapitalization.none : TextCapitalization.sentences,
        style: AppType.bodyStrong,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: Palette.surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(Radii.inner),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.l, Space.gutter, Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Add your own food', style: AppType.title),
            const SizedBox(height: Space.xs),
            Text(
              widget.scanned == null
                  ? 'Copy the numbers from the pack label.'
                  : 'Filled in from Open Food Facts. Check it against the pack.',
              style: AppType.small,
            ),
            const SizedBox(height: Space.l),
            field(_name, 'Name, e.g. Amul high-protein lassi'),
            field(_unit, 'Serving, e.g. 1 bottle, 1 scoop, 100 g'),
            Row(
              children: [
                Expanded(child: field(_kcal, 'Calories (kcal)', number: true)),
                const SizedBox(width: Space.m),
                Expanded(child: field(_protein, 'Protein (g)', number: true)),
              ],
            ),
            Row(
              children: [
                Expanded(child: field(_carbs, 'Carbs (g, optional)', number: true)),
                const SizedBox(width: Space.m),
                Expanded(child: field(_fat, 'Fat (g, optional)', number: true)),
              ],
            ),
            field(_grams, 'Serving weight in grams (optional)', number: true),
            const SizedBox(height: Space.s),
            FilledButton(
              onPressed: _valid && !_saving ? _save : null,
              child: const Text('Save food'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Describe a meal straight from the Diet page: finds the foods, lets you
/// check them, and logs them to [meal] on [day]. Returns how many were added.
Future<int> describeMeal(BuildContext context, {required Meal meal, required DateTime day}) async {
  final store = AppScope.storeOf(context);
  final catalog = await FoodCatalog.load();
  final usage = await store.foodUsage();
  final custom = await store.customFoods();
  if (!context.mounted) return 0;
  final at = day == dietToday() ? DateTime.now() : DateTime(day.year, day.month, day.day, 12);
  final entries = await showModalBottomSheet<List<FoodLogEntry>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Palette.chalk,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
    ),
    builder: (_) =>
        _DescribeMealSheet(catalog: catalog, usage: usage, custom: custom, meal: meal, at: at),
  );
  for (final e in entries ?? const <FoodLogEntry>[]) {
    await store.addFood(e);
  }
  return entries?.length ?? 0;
}

/// Type or say a meal; shows the foods found with amounts to adjust, and
/// pops the entries to add.
class _DescribeMealSheet extends StatefulWidget {
  const _DescribeMealSheet({
    required this.catalog,
    required this.usage,
    required this.custom,
    required this.meal,
    required this.at,
  });
  final FoodCatalog catalog;
  final Map<String, int> usage;
  final List<FoodItem> custom;
  final Meal meal;
  final DateTime at;

  @override
  State<_DescribeMealSheet> createState() => _DescribeMealSheetState();
}

class _DescribeMealSheetState extends State<_DescribeMealSheet> {
  final _text = TextEditingController();
  bool _busy = false;
  String? _problem;
  MealParse? _parse;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _say() async {
    final said = await listenForText(context, example: '"two rotis, a bowl of dal and some curd"');
    if (said == null || !mounted) return;
    _text.text = said;
    await _find();
  }

  Future<void> _find() async {
    final described = _text.text.trim();
    if (described.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final parse = await parseMeal(
        described,
        widget.catalog,
        usage: widget.usage,
        custom: widget.custom,
      );
      if (!mounted) return;
      setState(() {
        _parse = parse;
        if (parse.items.isEmpty) _problem = 'No foods found in that. Try naming them simply.';
      });
    } on CoachUnavailable catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _amountText(MealGuess g) {
    final n = g.amount == g.amount.roundToDouble()
        ? g.amount.toStringAsFixed(0)
        : g.amount.toStringAsFixed(1);
    return g.grams ? '$n g' : '$n × ${cleanUnit(g.food.unit)}';
  }

  /// Type the amount, in grams or in the food's unit.
  Future<void> _typeAmount(MealGuess g) async {
    final text = await showTextPrompt(
      context,
      title: g.food.name,
      label: g.grams ? 'Grams' : 'How many × ${cleanUnit(g.food.unit)}',
      initial: _amountText(g).split(' ').first,
      number: true,
      confirm: 'Set',
    );
    final v = double.tryParse(text?.replaceAll(',', '.') ?? '');
    if (v != null && v > 0 && mounted) setState(() => g.amount = v);
  }

  /// Grams or the food's own unit, for foods that know their weight.
  void _toggleGrams(MealGuess g) {
    final w = g.food.grams;
    if (w == null) return;
    setState(() {
      if (g.grams) {
        g.amount = (g.amount / w * 2).round() / 2;
        if (g.amount <= 0) g.amount = 0.5;
        g.grams = false;
      } else {
        g.amount = (g.amount * w).roundToDouble();
        g.grams = true;
      }
    });
  }

  /// Pick another food from the ones found for this item.
  Future<void> _swap(MealGuess g) async {
    if (g.candidates.length < 2) return;
    final picked = await showModalBottomSheet<FoodItem>(
      context: context,
      backgroundColor: Palette.chalk,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
      ),
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: Space.m),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.s),
              child: Text('"${g.said}" could be', style: AppType.heading),
            ),
            for (final f in g.candidates)
              ListTile(
                selected: f.id == g.food.id,
                title: Text(f.name, style: AppType.bodyStrong),
                subtitle: Text(
                  '${f.unitText} · ${f.kcal.round()} kcal · ${f.macroText}',
                  style: AppType.small,
                ),
                onTap: () => Navigator.pop(context, f),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) setState(() => g.swapTo(picked));
  }

  /// A food that wasn't found: add it from the pack label, then include it.
  Future<void> _addMissing(String name) async {
    final food = await showModalBottomSheet<FoodItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Palette.chalk,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
      ),
      builder: (_) => _CustomFoodSheet(initialName: name),
    );
    if (food == null || !mounted) return;
    setState(() {
      _parse!.notFound.remove(name);
      _parse!.items.add(MealGuess(said: name, food: food, amount: 1, candidates: [food]));
    });
  }

  void _step(MealGuess g, int dir) {
    setState(() {
      final step = g.grams ? 25.0 : 0.5;
      g.amount = (g.amount + dir * step).clamp(step, 5000);
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = _parse?.items ?? const <MealGuess>[];
    final kcal = items.fold(0.0, (t, g) => t + g.kcal);
    final protein = items.fold(0.0, (t, g) => t + g.protein);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.gutter, Space.l, Space.gutter, Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Describe what you ate', style: AppType.title),
            const SizedBox(height: Space.xs),
            Text(
              'The foods are matched to the food list, so the numbers come from it. '
              'Check the amounts before adding.',
              style: AppType.small,
            ),
            const SizedBox(height: Space.l),
            TextField(
              controller: _text,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              style: AppType.body,
              onSubmitted: (_) => _find(),
              decoration: InputDecoration(
                hintText: '2 rotis, a bowl of dal and curd',
                filled: true,
                fillColor: Palette.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(Radii.inner),
                  borderSide: BorderSide.none,
                ),
                suffixIcon: IconButton(
                  onPressed: _busy ? null : _say,
                  tooltip: 'Say it',
                  icon: const Icon(Icons.mic_none_rounded),
                ),
              ),
            ),
            const SizedBox(height: Space.s),
            OutlinedButton(
              onPressed: _busy ? null : _find,
              child: Text(_busy ? 'Finding foods…' : 'Find foods'),
            ),
            if (_problem != null) ...[
              const SizedBox(height: Space.s),
              Text(_problem!, style: AppType.small.copyWith(color: Palette.fault)),
            ],
            if (items.isNotEmpty) ...[
              const SizedBox(height: Space.l),
              for (final g in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.s),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Tap the name to swap the food, the amount to type it.
                            InkWell(
                              onTap: () => _swap(g),
                              child: Row(
                                children: [
                                  Flexible(child: Text(g.food.name, style: AppType.bodyStrong)),
                                  if (g.candidates.length > 1)
                                    Icon(
                                      Icons.swap_horiz_rounded,
                                      size: 18,
                                      color: Palette.graphite,
                                    ),
                                ],
                              ),
                            ),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                InkWell(
                                  onTap: () => _typeAmount(g),
                                  child: Text(
                                    _amountText(g),
                                    style: AppType.small.copyWith(
                                      color: Palette.accent,
                                      fontWeight: FontWeight.w700,
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ),
                                if (g.food.grams != null)
                                  InkWell(
                                    onTap: () => _toggleGrams(g),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 6),
                                      child: Text(
                                        g.grams ? '(use ${cleanUnit(g.food.unit)})' : '(use g)',
                                        style: AppType.small.copyWith(fontSize: 12),
                                      ),
                                    ),
                                  ),
                                Text(
                                  ' · ${g.kcal.round()} kcal · ${macros(g.protein, g.carbs, g.fat)}',
                                  style: AppType.small,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => _step(g, -1),
                        tooltip: 'Less',
                        icon: const Icon(Icons.remove_circle_outline_rounded),
                      ),
                      IconButton(
                        onPressed: () => _step(g, 1),
                        tooltip: 'More',
                        icon: const Icon(Icons.add_circle_outline_rounded),
                      ),
                      IconButton(
                        onPressed: () => setState(() => items.remove(g)),
                        tooltip: 'Remove',
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
              for (final name in [..._parse!.notFound])
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => _addMissing(name),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text('"$name" isn\u2019t in the list. Add it yourself'),
                  ),
                ),
              const SizedBox(height: Space.m),
              FilledButton(
                onPressed: () => Navigator.of(context).pop([
                  for (final g in items)
                    FoodLogEntry.of(
                      g.food,
                      at: widget.at,
                      meal: widget.meal,
                      amount: g.amount,
                      grams: g.grams ? g.amount : null,
                    ),
                ]),
                child: Text(
                  'Add ${items.length} ${items.length == 1 ? 'food' : 'foods'} · '
                  '${kcal.round()} kcal, ${protein.round()} g protein',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
