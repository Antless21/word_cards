import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

import 'learning_progress.dart';
import 'settings_service.dart';
import 'theme.dart';
import 'training.dart';

final reminders = ReminderService();

int remainingToday(Map<String, WordStats> stats, DateTime now, int target) {
  final ids = {
    for (final item in stats.entries)
      if (item.value.lastPracticed != null &&
          calendarDay(item.value.lastPracticed!) == calendarDay(now))
        item.key.substring(item.key.indexOf(':') + 1),
  };
  return (target - ids.length).clamp(0, target);
}

String reminderText(int count) {
  final word = switch (count % 100) {
    >= 11 && <= 14 => 'слов',
    _ => switch (count % 10) {
      1 => 'слово',
      2 || 3 || 4 => 'слова',
      _ => 'слов',
    },
  };
  return 'Сегодня $count $word на повторение';
}

class ReminderService {
  bool get supported =>
      !kIsWeb && [TargetPlatform.android, TargetPlatform.iOS].contains(defaultTargetPlatform);
  final plugin = FlutterLocalNotificationsPlugin();
  bool initialized = false;
  Future<void> setup() async {
    if (!initialized) {
      zones.initializeTimeZones();
      await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_practice'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      initialized = true;
    }
    final zone = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(zone.identifier));
  }

  Future<bool> permission() async {
    await setup();
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await plugin
              .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
              ?.requestNotificationsPermission() ??
          false;
    }
    return await plugin
            .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
            ?.requestPermissions(alert: true, sound: true) ??
        false;
  }

  Future<bool> _queue = Future.value(true);
  Future<bool> sync({bool todayOnly = false}) => _queue = _queue.then((_) async {
    if (!supported) return true;
    try {
      await setup();
      final now = tz.TZDateTime.now(tz.local);
      final remaining = remainingToday(await readStats(), now, settings.target);
      for (int i = 0; i < (todayOnly ? 1 : 30); i++) {
        final date = tz.TZDateTime(
          tz.local,
          now.year,
          now.month,
          now.day + i,
          settings.minutes ~/ 60,
          settings.minutes % 60,
        );
        final id = 8100 + calendarDay(date) % 30;
        final count = i == 0 ? remaining : settings.target;
        if (!settings.reminders || count == 0 || !date.isAfter(now)) {
          await plugin.cancel(id: id);
          continue;
        }
        await plugin.zonedSchedule(
          id: id,
          title: 'Время английского',
          body: reminderText(count),
          scheduledDate: date,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails('daily_practice', 'Ежедневные занятия'),
            iOS: DarwinNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
      return true;
    } catch (e) {
      debugPrint('Notifications: $e');
      return false;
    }
  });
}

class ReminderScreen extends StatefulWidget {
  const ReminderScreen({super.key});
  @override
  State<ReminderScreen> createState() => _ReminderScreenState();
}

class _ReminderScreenState extends State<ReminderScreen> {
  bool busy = false;
  String? error;
  Future<void> change(bool enabled, [int? minutes]) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (enabled && !await reminders.permission()) {
        error = 'Разреши уведомления в системных настройках приложения.';
        return;
      }
      await settings.update(reminders: enabled, minutes: minutes);
      if (!await reminders.sync()) error = 'Не удалось обновить расписание. Попробуй ещё раз.';
    } catch (_) {
      error = 'Не удалось настроить уведомления.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final time = TimeOfDay(hour: settings.minutes ~/ 60, minute: settings.minutes % 60);
    final clock =
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Напоминания')),
      body: SafeArea(
        child: PageWidth(
          child: ListView(
            padding: Spacing.inset,
            children: [
              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text('Напоминать каждый день'),
                      value: settings.reminders,
                      onChanged: busy ? null : (v) => change(v),
                    ),
                    ListTile(
                      leading: const Icon(Icons.schedule_rounded),
                      title: const Text('Время'),
                      subtitle: const Text('По местному времени'),
                      trailing: Text(
                        clock,
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      onTap: busy
                          ? null
                          : () async {
                              final value = await showTimePicker(
                                context: context,
                                initialTime: time,
                                helpText: 'Время напоминания',
                                cancelText: 'Отмена',
                                confirmText: 'Готово',
                                hourLabelText: 'Часы',
                                minuteLabelText: 'Минуты',
                                builder: (context, child) => MediaQuery(
                                  data: MediaQuery.of(context)
                                      .copyWith(alwaysUse24HourFormat: true),
                                  child: child!,
                                ),
                              );
                              if (value != null && mounted) {
                                await change(settings.reminders, value.hour * 60 + value.minute);
                              }
                            },
                    ),
                  ],
                ),
              ),
              Spacing.large,
              Text('Пример уведомления', style: theme.textTheme.titleMedium),
              Spacing.small,
              Card(
                child: ListTile(
                  contentPadding: Spacing.inset,
                  leading: Icon(Icons.notifications_active_outlined, color: context.palette.accent),
                  title: const Text('Время английского'),
                  subtitle: Text(reminderText(settings.target)),
                ),
              ),
              Spacing.medium,
              Text(
                'Покажем, сколько слов осталось до дневной цели. Если выполнишь её раньше, в этот день напоминания не будет.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (error != null)
                Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ),
        ),
      ),
    );
  }
}
