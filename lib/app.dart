import 'dart:async';

import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'diet/diet_log.dart';
import 'home_widget_sync.dart';
import 'reminders/reminders.dart';
import 'ui/screens/add_food_screen.dart';
import 'theme/theme_mode.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;

import 'data/units.dart';
import 'data/workout_store.dart';
import 'theme/app_theme.dart';
import 'theme/tokens.dart';
import 'ui/screens/coach_chat_screen.dart';
import 'ui/screens/diet_screen.dart';
import 'ui/screens/log_screen.dart';
import 'ui/screens/progress_screen.dart';
import 'ui/screens/today_screen.dart';
import 'ui/widgets/camera_sheet.dart';

/// Makes the workout store available to every screen.
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.store, required super.child});

  final WorkoutStore store;

  static WorkoutStore storeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.store;

  @override
  bool updateShouldNotify(AppScope old) => old.store != store;
}

class PlumbApp extends StatelessWidget {
  const PlumbApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Switching light and dark rebuilds the whole app with the new palette;
    // the open tab is remembered across the rebuild.
    return ValueListenableBuilder<bool>(
      valueListenable: darkMode,
      builder: (context, dark, _) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: MaterialApp(
          key: ValueKey(dark),
          title: 'Plumb',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          home: const HomeShell(),
        ),
      ),
    );
  }
}

/// Space to leave at the bottom of scrolling pages so the floating
/// navigation bar and the Ask coach button never cover content.
const navClearance = 176.0;

/// Today, Progress and Workout as side-by-side pages: swipe between them, or tap the
/// navigation bar, whose white pill slides along with the page.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  /// The tab that was open, kept when the app rebuilds for a theme change.
  static int _lastPage = 0;

  final _pages = PageController(initialPage: _lastPage);

  /// Bumped whenever a set is saved, so both pages reload their numbers.
  int _revision = 0;

  /// Bumped when the weight unit changes, so every page redraws its numbers.
  int _unitRevision = 0;

  /// The home-screen widget and the gym reminders both reflect your log.
  void _refreshOutside() {
    final store = AppScope.storeOf(context);
    syncHomeWidget(store);
    rescheduleReminders(store);
  }

  void _changed() {
    setState(() => _revision++);
    _refreshOutside();
  }

  /// The coach button slides away while you scroll down a page, so it never
  /// sits on top of what you're reading, and comes back when you scroll up.
  bool _coachVisible = true;

  bool _onScroll(UserScrollNotification n) {
    if (n.metrics.axis != Axis.vertical) return false;
    final show = switch (n.direction) {
      ScrollDirection.reverse => n.metrics.pixels <= 0,
      ScrollDirection.forward => true,
      ScrollDirection.idle => _coachVisible,
    };
    if (show != _coachVisible) setState(() => _coachVisible = show);
    return false;
  }

  void _unitChanged() => setState(() {
    _revision++;
    _unitRevision++;
  });

  /// Whether the launch from a widget tap was handled; the shell is rebuilt
  /// on a theme change and must not repeat it.
  static bool _launchHandled = false;
  StreamSubscription<Uri?>? _widgetTaps;
  late final _lifecycle = AppLifecycleListener(
    onHide: () {
      if (mounted) _refreshOutside();
    },
  );

  @override
  void initState() {
    super.initState();
    weightUnit.addListener(_unitChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshOutside();
    });
    _lifecycle;
    _widgetTaps = HomeWidget.widgetClicked.listen(_openFromWidget);
    if (!_launchHandled) {
      _launchHandled = true;
      HomeWidget.initiallyLaunchedFromHomeWidget().then(_openFromWidget, onError: (_) {});
    }
  }

  /// Opens what a home-screen widget button points at (plumb://food etc.).
  Future<void> _openFromWidget(Uri? uri) async {
    if (uri == null || uri.scheme != 'plumb') return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    void page(int i) {
      if (_pages.hasClients) _pages.jumpToPage(i);
    }

    final navigator = Navigator.of(context);
    navigator.popUntil((r) => r.isFirst);
    switch (uri.host) {
      case 'today':
        page(0);
      case 'diet':
        page(3);
      case 'workout':
        page(2);
      case 'food':
        page(3);
        final added = await navigator.push<bool>(
          MaterialPageRoute(
            builder: (_) => AddFoodScreen(meal: Meal.at(DateTime.now()), day: dietToday()),
          ),
        );
        if (added == true && mounted) _changed();
      case 'camera':
        showCameraSheet(context, onDone: _changed);
      case 'coach':
        navigator.push(MaterialPageRoute<void>(builder: (_) => const CoachChatScreen()));
    }
  }

  @override
  void dispose() {
    _widgetTaps?.cancel();
    _lifecycle.dispose();
    weightUnit.removeListener(_unitChanged);
    _pages.dispose();
    super.dispose();
  }

  /// A floating button that slides away while you scroll down.
  Widget _floating(Widget button) => AnimatedSlide(
    offset: _coachVisible ? Offset.zero : const Offset(0, 0.4),
    duration: const Duration(milliseconds: 220),
    curve: Curves.easeOutCubic,
    child: AnimatedOpacity(
      opacity: _coachVisible ? 1 : 0,
      duration: const Duration(milliseconds: 180),
      child: IgnorePointer(ignoring: !_coachVisible, child: button),
    ),
  );

  void _goTo(int page) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (reduceMotion) {
      _pages.jumpToPage(page);
    } else {
      _pages.animateToPage(
        page,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            NotificationListener<UserScrollNotification>(
              onNotification: _onScroll,
              child: PageView(
                controller: _pages,
                onPageChanged: (i) => setState(() => _lastPage = i),
                children: [
                  TodayScreen(
                    key: ValueKey('today$_unitRevision'),
                    revision: _revision,
                    onSetSaved: _changed,
                    onOpenDiet: () => _goTo(3),
                  ),
                  ProgressScreen(
                    key: ValueKey('progress$_unitRevision'),
                    revision: _revision,
                    onSetSaved: _changed,
                  ),
                  // The workout page keeps its search and scroll position when
                  // other pages refresh; only a unit change rebuilds it.
                  LogScreen(key: ValueKey('workout$_unitRevision'), onLogged: _changed),
                  DietScreen(
                    key: ValueKey('diet$_unitRevision'),
                    revision: _revision,
                    onChanged: _changed,
                  ),
                ],
              ),
            ),
            Positioned(
              left: Space.gutter,
              bottom: 68 + Space.m + Space.l + MediaQuery.paddingOf(context).bottom,
              // The camera button only on Today; elsewhere it got in the way.
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: _lastPage == 0
                    ? _floating(
                        CameraButton(onPressed: () => showCameraSheet(context, onDone: _changed)),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
            Positioned(
              right: Space.gutter,
              bottom: 68 + Space.m + Space.l + MediaQuery.paddingOf(context).bottom,
              child: _floating(
                AskCoachButton(
                  onPressed: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute<void>(builder: (_) => const CoachChatScreen())),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(Space.gutter, 0, Space.gutter, Space.m),
        child: PillNavBar(
          controller: _pages,
          onSelect: _goTo,
          items: const [
            PillNavItem(icon: Icons.wb_sunny_outlined, label: 'Today'),
            PillNavItem(icon: Icons.insights_rounded, label: 'Progress'),
            PillNavItem(icon: Icons.edit_note_rounded, label: 'Workout'),
            PillNavItem(icon: Icons.restaurant_rounded, label: 'Diet'),
          ],
        ),
      ),
    );
  }
}

/// Small round button, always at the bottom right, that opens the AI coach.
/// A soft ring around it marks it as the assistant, like the reference design.
class AskCoachButton extends StatelessWidget {
  const AskCoachButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Ask coach',
      excludeSemantics: true,
      child: Tooltip(
        message: 'Ask coach',
        child: GestureDetector(
          onTap: onPressed,
          // A pill: the sparkle and the word "Ask", so it reads as the AI.
          child: Container(
            height: 56,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              color: Palette.accent.withValues(alpha: 0.18),
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: Space.l),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(23),
                color: Palette.accent,
                boxShadow: [
                  BoxShadow(
                    color: Palette.accent.withValues(alpha: 0.4),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_awesome_rounded, color: Palette.accent2, size: 20),
                  const SizedBox(width: 6),
                  Text(
                    'Ask',
                    style: AppType.bodyStrong.copyWith(color: Palette.onAccent, fontSize: 16),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Round button at the bottom left that opens the camera: the counterpart of
/// the coach button, dark with an orange camera, so the two never look alike.
class CameraButton extends StatelessWidget {
  const CameraButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Count with the camera',
      excludeSemantics: true,
      child: Tooltip(
        message: 'Count with the camera',
        child: GestureDetector(
          onTap: onPressed,
          child: Container(
            width: 64,
            height: 64,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Palette.slate.withValues(alpha: 0.14),
            ),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Palette.slate,
                boxShadow: Shadows.lifted,
              ),
              child: Icon(Icons.videocam_rounded, color: Palette.accent, size: 26),
            ),
          ),
        ),
      ),
    );
  }
}

class PillNavItem {
  const PillNavItem({required this.icon, required this.label});
  final IconData icon;
  final String label;
}

/// Dark floating bar. A white pill marks the current page and slides with
/// the page as you swipe; the current item shows its label and an accent
/// icon, the others just an icon.
class PillNavBar extends StatelessWidget {
  const PillNavBar({
    super.key,
    required this.items,
    required this.controller,
    required this.onSelect,
  });

  final List<PillNavItem> items;
  final PageController controller;
  final ValueChanged<int> onSelect;

  static const _pad = 6.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 68,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.control),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: Palette.dark
              ? const [Color(0xFF3A3532), Color(0xFF242120)]
              : const [Color(0xFF4A4A4D), Color(0xFF2C2C2E)],
        ),
        boxShadow: Shadows.lifted,
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final itemWidth = (box.maxWidth - 2 * _pad) / items.length;
          return AnimatedBuilder(
            animation: controller,
            builder: (context, _) {
              final page = controller.hasClients && controller.position.haveDimensions
                  ? controller.page ?? 0
                  : controller.initialPage.toDouble();
              return Stack(
                children: [
                  Positioned(
                    left: _pad + page * itemWidth,
                    top: _pad,
                    bottom: _pad,
                    width: itemWidth,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        // White in light mode, warm beige in dark mode.
                        color: Palette.dark ? Palette.slate : Palette.surface,
                        borderRadius: BorderRadius.circular(Radii.control),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    left: _pad,
                    right: _pad,
                    child: Row(
                      children: [
                        for (var i = 0; i < items.length; i++)
                          Expanded(child: _item(i, (1 - (page - i).abs()).clamp(0.0, 1.0))),
                      ],
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  /// [t] is 1 when this item is the current page, 0 when fully away.
  Widget _item(int i, double t) {
    final item = items[i];
    return Semantics(
      selected: t > 0.5,
      button: true,
      label: item.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onSelect(i),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Color.lerp(Colors.white.withValues(alpha: 0.12), Palette.accent, t),
              ),
              child: Icon(item.icon, size: 18, color: Fixed.surface),
            ),
            Flexible(
              child: ClipRect(
                child: Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: t,
                  child: Opacity(
                    opacity: t,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Text(
                        item.label,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.fade,
                        style: AppType.bodyStrong.copyWith(
                          fontSize: 14,
                          color: Palette.dark ? Palette.chalk : Palette.slate,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
