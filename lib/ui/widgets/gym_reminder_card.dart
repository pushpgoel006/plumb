import 'package:flutter/material.dart';

import '../../app.dart';
import '../../reminders/reminders.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'soft_card.dart';

/// Settings: the gym reminder. Bob nudges you 30 minutes before gym time on
/// the days you pick, with a new line each time.
class GymReminderCard extends StatelessWidget {
  const GymReminderCard({super.key});

  Future<void> _save(BuildContext context, GymReminder r) async {
    final store = AppScope.storeOf(context);
    final messenger = ScaffoldMessenger.of(context);
    if (r.enabled && !gymReminder.value.enabled) {
      final allowed = await requestReminderPermission();
      if (!allowed) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Notifications are off for Plumb. Allow them in the phone settings.'),
          ),
        );
        return;
      }
    }
    await saveGymReminder(r);
    await rescheduleReminders(store);
  }

  @override
  Widget build(BuildContext context) {
    const days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return SoftCard(
      child: ValueListenableBuilder<GymReminder>(
        valueListenable: gymReminder,
        builder: (context, r, _) {
          final time = TimeOfDay(hour: r.minutes ~/ 60, minute: r.minutes % 60);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Gym reminder', style: AppType.heading)),
                  Switch(
                    value: r.enabled,
                    onChanged: (v) => _save(context, r.copyWith(enabled: v)),
                  ),
                ],
              ),
              Text(
                'Bob, the plumb bob, nudges you 30 minutes before the gym with a new line every '
                'time, and fights for your streak.',
                style: AppType.small,
              ),
              if (r.enabled) ...[
                const SizedBox(height: Space.m),
                // A plain row: the theme makes outlined buttons full width,
                // which squeezed the label in a ListTile.
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Gym time', style: AppType.bodyStrong),
                          Text(
                            'Reminder at ${_fmt(context, r.minutes - 30)}',
                            style: AppType.small,
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton(
                      onPressed: () async {
                        final picked = await showTimePicker(context: context, initialTime: time);
                        if (picked != null && context.mounted) {
                          await _save(
                            context,
                            r.copyWith(minutes: picked.hour * 60 + picked.minute),
                          );
                        }
                      },
                      style: OutlinedButton.styleFrom(minimumSize: const Size(110, 44)),
                      child: Text(time.format(context)),
                    ),
                  ],
                ),
                const SizedBox(height: Space.s),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (var d = 1; d <= 7; d++)
                      _DayChip(
                        label: days[d - 1],
                        selected: r.days.contains(d),
                        onTap: () {
                          final next = {...r.days};
                          next.contains(d) ? next.remove(d) : next.add(d);
                          _save(context, r.copyWith(days: next));
                        },
                      ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: r.nudges,
                  onChanged: (v) => _save(context, r.copyWith(nudges: v)),
                  title: Text('Follow-up nudges', style: AppType.bodyStrong),
                  subtitle: Text(
                    '"Still on?" two hours after gym time if nothing is logged, and a last call '
                    'on the evening your weekly goal is at risk.',
                    style: AppType.small,
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => previewReminder(AppScope.storeOf(context)),
                    icon: Icon(Icons.notifications_active_outlined, color: Palette.accent2),
                    label: const Text('Send a test from Bob'),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  static String _fmt(BuildContext context, int minutes) {
    final m = (minutes + 24 * 60) % (24 * 60);
    return TimeOfDay(hour: m ~/ 60, minute: m % 60).format(context);
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? Palette.accent : Palette.inset,
        ),
        child: Text(
          label,
          style: AppType.bodyStrong.copyWith(
            color: selected ? Palette.onAccent : Palette.graphite,
            fontSize: 14,
          ),
        ),
      ),
    );
  }
}
