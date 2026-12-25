import { Task, TaskType, RepeatType } from './TaskModels';

export class TaskScheduler {
  public static formatDate(d: Date): string {
    const year = d.getFullYear();
    const month = (d.getMonth() + 1).toString().padStart(2, '0');
    const day = d.getDate().toString().padStart(2, '0');
    return `${year}-${month}-${day}`;
  }

  public static parseDateTime(str: string): Date {
    const parts = str.trim().split(' ');
    const dateParts = parts[0].split('-');
    const year = parseInt(dateParts[0], 10);
    const month = parseInt(dateParts[1], 10) - 1;
    const day = parseInt(dateParts[2], 10);

    if (parts.length > 1) {
      const timeParts = parts[1].split(':');
      const hours = parseInt(timeParts[0], 10);
      const minutes = parseInt(timeParts[1], 10);
      return new Date(year, month, day, hours, minutes, 0, 0);
    }
    return new Date(year, month, day, 0, 0, 0, 0);
  }

  public static matchesRepeatRule(taskStart: Date, targetDay: Date, repeat: RepeatType): boolean {
    const startMidnight = new Date(taskStart.getFullYear(), taskStart.getMonth(), taskStart.getDate());
    const targetMidnight = new Date(targetDay.getFullYear(), targetDay.getMonth(), targetDay.getDate());

    if (targetMidnight.getTime() < startMidnight.getTime()) {
      return false;
    }

    const diffDays = Math.round((targetMidnight.getTime() - startMidnight.getTime()) / 86400000);

    switch (repeat) {
      case RepeatType.ONCE:
        return diffDays === 0;
      case RepeatType.WEEKLY:
        return diffDays % 7 === 0;
      case RepeatType.BIWEEKLY:
        return diffDays % 14 === 0;
      case RepeatType.MONTHLY:
        return taskStart.getDate() === targetDay.getDate();
      case RepeatType.YEARLY:
        return taskStart.getDate() === targetDay.getDate() && taskStart.getMonth() === targetDay.getMonth();
      default:
        return diffDays === 0;
    }
  }

  // Возвращает ключ активного цикла ("YYYY-MM-DD"), если задача активна сейчас, или "" если не активна
  public static getActiveCycleKey(task: Task, now: Date): string {
    const startDt = TaskScheduler.parseDateTime(task.startDateStr);
    const endDt = TaskScheduler.parseDateTime(task.endDateStr);
    const nowMs = now.getTime();

    if (task.type === TaskType.SIMPLE) {
      if (TaskScheduler.matchesRepeatRule(startDt, now, task.repeatType)) {
        return TaskScheduler.formatDate(now);
      }
      return '';
    }

    if (task.type === TaskType.LESSON) {
      if (!TaskScheduler.matchesRepeatRule(startDt, now, task.repeatType)) {
        return '';
      }
      const todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate(), startDt.getHours(), startDt.getMinutes());
      const todayEnd = new Date(now.getFullYear(), now.getMonth(), now.getDate(), endDt.getHours(), endDt.getMinutes());
      if (nowMs >= (todayStart.getTime() - 600000) && nowMs <= (todayEnd.getTime() + 600000)) {
        return TaskScheduler.formatDate(now);
      }
      return '';
    }

    if (task.type === TaskType.TIME_BOUND) {
      const durationMs = endDt.getTime() - startDt.getTime();
      const dayMidnight = new Date(now.getFullYear(), now.getMonth(), now.getDate());
      const maxDaysLookback = Math.ceil(durationMs / 86400000) + 1;

      for (let i = 0; i <= maxDaysLookback; i++) {
        const candidateDay = new Date(dayMidnight.getTime() - i * 86400000);
        if (TaskScheduler.matchesRepeatRule(startDt, candidateDay, task.repeatType)) {
          const cycleStart = new Date(candidateDay.getFullYear(), candidateDay.getMonth(), candidateDay.getDate(), startDt.getHours(), startDt.getMinutes());
          const cycleEnd = new Date(cycleStart.getTime() + durationMs);
          if (nowMs >= cycleStart.getTime() && nowMs <= cycleEnd.getTime()) {
            return TaskScheduler.formatDate(candidateDay);
          }
        }
      }
      return '';
    }

    if (task.type === TaskType.DEADLINE) {
      if (task.repeatType === RepeatType.ONCE) {
        if (nowMs <= (endDt.getTime() + 60000)) {
          return TaskScheduler.formatDate(endDt);
        }
        return '';
      } else {
        // Для повторяющихся дедлайнов ищем ближайший предстоящий цикл сдачи
        const todayMidnight = new Date(now.getFullYear(), now.getMonth(), now.getDate());
        for (let i = 0; i <= 366; i++) {
          const candidateDay = new Date(todayMidnight.getTime() + i * 86400000);
          if (TaskScheduler.matchesRepeatRule(endDt, candidateDay, task.repeatType)) {
            const cycleDeadline = new Date(candidateDay.getFullYear(), candidateDay.getMonth(), candidateDay.getDate(), endDt.getHours(), endDt.getMinutes());
            if (nowMs <= (cycleDeadline.getTime() + 60000)) {
              return TaskScheduler.formatDate(candidateDay);
            }
          }
        }
        return '';
      }
    }

    return '';
  }

  public static isTaskActiveNow(task: Task, now: Date): boolean {
    return TaskScheduler.getActiveCycleKey(task, now) !== '';
  }

  public static isTaskScheduledForDate(task: Task, targetDate: Date): boolean {
    const startDt = TaskScheduler.parseDateTime(task.startDateStr);
    const endDt = TaskScheduler.parseDateTime(task.endDateStr);
    const targetMidnight = new Date(targetDate.getFullYear(), targetDate.getMonth(), targetDate.getDate());

    if (task.type === TaskType.SIMPLE || task.type === TaskType.LESSON) {
      return TaskScheduler.matchesRepeatRule(startDt, targetMidnight, task.repeatType);
    }

    if (task.type === TaskType.TIME_BOUND) {
      const startMidnight = new Date(startDt.getFullYear(), startDt.getMonth(), startDt.getDate());
      const endMidnight = new Date(endDt.getFullYear(), endDt.getMonth(), endDt.getDate());
      const spanDays = Math.round((endMidnight.getTime() - startMidnight.getTime()) / 86400000);

      for (let i = 0; i <= spanDays; i++) {
        const candidateStart = new Date(targetMidnight.getTime() - i * 86400000);
        if (TaskScheduler.matchesRepeatRule(startMidnight, candidateStart, task.repeatType)) {
          return true;
        }
      }
      return false;
    }

    if (task.type === TaskType.DEADLINE) {
      const endMidnight = new Date(endDt.getFullYear(), endDt.getMonth(), endDt.getDate());
      return TaskScheduler.matchesRepeatRule(endMidnight, targetMidnight, task.repeatType);
    }

    return false;
  }
}