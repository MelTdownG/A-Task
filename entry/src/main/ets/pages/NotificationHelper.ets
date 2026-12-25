import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { common } from '@kit.AbilityKit';
import { Task, TaskType, RepeatType } from './TaskModels';
import { TaskScheduler } from './TaskScheduler';
import { AppStrings } from './AppStrings';

export class NotificationHelper {
  // Запрос разрешения на показ уведомлений при первом запуске
  public static requestPermission(context: common.UIAbilityContext): void {
    notificationManager.isNotificationEnabled()
      .then((enabled: boolean) => {
        if (!enabled) {
          notificationManager.requestEnableNotification(context)
            .catch((err: Error) => {
              console.warn('Пользователь отклонил уведомления: ' + err.message);
            });
        }
      })
      .catch((err: Error) => {
        console.error('Ошибка проверки прав уведомлений: ' + err.message);
      });
  }

  // Полная синхронизация системных напоминаний со списком задач
  public static syncAllReminders(tasks: Array<Task>): void {
    // Сначала очищаем старые напоминания нашего приложения, чтобы избежать дублей
    reminderAgentManager.cancelAllReminders()
      .then(() => {
        const now = new Date();
        tasks.forEach((task: Task) => {
          NotificationHelper.scheduleForSingleTask(task, now);
        });
      })
      .catch((err: Error) => {
        console.error('Ошибка сброса напоминаний: ' + err.message);
      });
  }

  private static scheduleForSingleTask(task: Task, now: Date): void {
    // Если одноразовая задача уже выполнена — уведомления не нужны
    if (task.repeatType === RepeatType.ONCE && task.isCompleted) {
      return;
    }

    const startDt = TaskScheduler.parseDateTime(task.startDateStr);
    const endDt = TaskScheduler.parseDateTime(task.endDateStr);
    const nowMs = now.getTime();

    // Находим ближайшую дату срабатывания задачи (сегодня или в будущем)
    let targetDay: Date | null = null;
    const todayMidnight = new Date(now.getFullYear(), now.getMonth(), now.getDate());

    if (task.type === TaskType.DEADLINE && task.repeatType === RepeatType.ONCE) {
      targetDay = new Date(endDt.getFullYear(), endDt.getMonth(), endDt.getDate());
    } else {
      for (let i = 0; i <= 366; i++) {
        const candidate = new Date(todayMidnight.getTime() + i * 86400000);
        const baseDate = task.type === TaskType.DEADLINE ? endDt : startDt;
        if (TaskScheduler.matchesRepeatRule(baseDate, candidate, task.repeatType)) {
          // Если задача уже выполнена именно в этот цикл — ищем следующий цикл
          if (task.lastCompletedCycle === TaskScheduler.formatDate(candidate)) {
            continue;
          }
          targetDay = candidate;
          break;
        }
      }
    }

    if (targetDay === null) {
      return;
    }

    // Вычисляем точные моменты времени (Старт, За 1 час до конца, Конец)
    if (task.type === TaskType.SIMPLE) {
      // Для простой задачи ставим уведомление на начало дня (08:00)
      const morningStart = new Date(targetDay.getFullYear(), targetDay.getMonth(), targetDay.getDate(), 8, 0, 0);
      if (morningStart.getTime() > nowMs) {
        NotificationHelper.publishCalendarReminder(morningStart, AppStrings.NOTIF_TITLE_START, `${AppStrings.NOTIF_BODY_START}${task.title}`);
      }
      return;
    }

    const durationMs = endDt.getTime() - startDt.getTime();
    const cycleStart = new Date(targetDay.getFullYear(), targetDay.getMonth(), targetDay.getDate(), startDt.getHours(), startDt.getMinutes(), 0);
    const cycleEnd = task.type === TaskType.DEADLINE
      ? new Date(targetDay.getFullYear(), targetDay.getMonth(), targetDay.getDate(), endDt.getHours(), endDt.getMinutes(), 0)
      : new Date(cycleStart.getTime() + durationMs);

    // 1. Уведомление о начале (для Урока — за 10 минут до начала, для Задачи на время — ровно в старт)
    if (task.type === TaskType.LESSON) {
      const lessonAlertStart = new Date(cycleStart.getTime() - 600000);
      if (lessonAlertStart.getTime() > nowMs) {
        NotificationHelper.publishCalendarReminder(lessonAlertStart, AppStrings.NOTIF_TITLE_START, `${AppStrings.NOTIF_BODY_START}${task.title}`);
      }
    } else if (task.type === TaskType.TIME_BOUND) {
      if (cycleStart.getTime() > nowMs) {
        NotificationHelper.publishCalendarReminder(cycleStart, AppStrings.NOTIF_TITLE_START, `${AppStrings.NOTIF_BODY_START}${task.title}`);
      }
    }

    // 2. Уведомление за 1 час до окончания (3 600 000 мс)
    const oneHourBeforeEnd = new Date(cycleEnd.getTime() - 3600000);
    if (oneHourBeforeEnd.getTime() > nowMs) {
      NotificationHelper.publishCalendarReminder(oneHourBeforeEnd, AppStrings.NOTIF_TITLE_HOUR_LEFT, `${AppStrings.NOTIF_BODY_HOUR_LEFT}${task.title}`);
    }

    // 3. Уведомление об истечении срока
    if (cycleEnd.getTime() > nowMs) {
      NotificationHelper.publishCalendarReminder(cycleEnd, AppStrings.NOTIF_TITLE_END, `${AppStrings.NOTIF_BODY_END}${task.title}`);
    }
  }

  // Регистрация одного системного календарного напоминания в HarmonyOS
  private static publishCalendarReminder(triggerDate: Date, title: string, content: string): void {
    const reminder: reminderAgentManager.ReminderRequestCalendar = {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
      dateTime: {
        year: triggerDate.getFullYear(),
        month: triggerDate.getMonth() + 1,
        day: triggerDate.getDate(),
        hour: triggerDate.getHours(),
        minute: triggerDate.getMinutes(),
        second: 0
      },
      title: title,
      content: content,
      ringDuration: 5,
      snoozeTimes: 0
    };

    reminderAgentManager.publishReminder(reminder)
      .then((reminderId: number) => {
        console.info(`Напоминание запланировано (ID: ${reminderId}) на ${triggerDate.toString()}`);
      })
      .catch((err: Error) => {
        console.error('Ошибка публикации напоминания: ' + err.message);
      });
  }
}