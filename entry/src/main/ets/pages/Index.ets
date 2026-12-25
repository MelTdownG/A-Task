import { router } from '@kit.ArkUI';
import dataPreferences from '@ohos.data.preferences';
import { common } from '@kit.AbilityKit';
import { ThemeColors } from './ThemeColors';
import { AppStrings } from './AppStrings';
import { Task, TaskDto, TaskType, RepeatType, WeeklyProgress } from './TaskModels';
import { TaskScheduler } from './TaskScheduler';
import { NotificationHelper } from './NotificationHelper';

interface WeeklyRecord {
  weekStart: string; // Дата понедельника в формате YYYY-MM-DD
  score: number;
}

@Entry
@ComponentV2
struct Index {
  @Local tasks: Array<Task> = [];
  @Local selectedTaskIds: Array<string> = [];
  @Local selectedDate: string = '';
  @Local progress: WeeklyProgress = new WeeklyProgress(0, 0, 0);

  private weeklyHistory: Array<WeeklyRecord> = [];
  private context = getContext(this) as common.UIAbilityContext;

  aboutToAppear(): void {
    this.selectedDate = TaskScheduler.formatDate(new Date());
    NotificationHelper.requestPermission(this.context);
  }

  onPageShow(): void {
    this.selectedDate = TaskScheduler.formatDate(new Date());
    this.loadAllDataFromDisk();
  }

  // Возвращает дату понедельника для переданной даты в формате YYYY-MM-DD
  private getMondayKey(date: Date): string {
    const day = date.getDay(); // 0 (Вс) .. 6 (Сб)
    const diff = day === 0 ? -6 : 1 - day;
    const monday = new Date(date.getFullYear(), date.getMonth(), date.getDate() + diff);
    return TaskScheduler.formatDate(monday);
  }

  // Загрузка задач и истории рейтинга с диска
  private loadAllDataFromDisk(): void {
    const now = new Date();
    const currentMondayKey = this.getMondayKey(now);

    dataPreferences.getPreferences(this.context, AppStrings.PREFERENCES_NAME)
      .then((preferences: dataPreferences.Preferences) => {
        return preferences.get(AppStrings.PREFS_KEY_TASKS, '').then((tasksVal: dataPreferences.ValueType) => {
          const tasksJson: string = tasksVal as string;
          if (tasksJson !== '') {
            const loadedRaw = JSON.parse(tasksJson) as Array<TaskDto>;
            let needsDiskCleanup = false;
            const validTasks: Array<Task> = [];

            loadedRaw.forEach((t: TaskDto) => {
              const savedCycle = t.lastCompletedCycle ?? (t.isCompleted ? 'legacy' : '');
              const taskObj = new Task(
                t.id, t.title, t.type, t.repeatType, t.importance, t.startDateStr, t.endDateStr, savedCycle
              );

              if (taskObj.repeatType === RepeatType.ONCE) {
                taskObj.isCompleted = savedCycle !== '';

                // Если одноразовая задача выполнена на прошлой неделе или раньше — удаляем её с диска
                if (taskObj.isCompleted) {
                  if (savedCycle === 'legacy') {
                    needsDiskCleanup = true;
                    return; // Пропускаем задачу (не добавляем в актуальный список)
                  }
                  const completedDate = TaskScheduler.parseDateTime(savedCycle);
                  const completedMondayKey = this.getMondayKey(completedDate);
                  if (completedMondayKey < currentMondayKey) {
                    needsDiskCleanup = true;
                    return; // Неделя завершилась — задача сгорает и очищается
                  }
                }
              } else {
                const currentCycle = TaskScheduler.getActiveCycleKey(taskObj, now);
                taskObj.isCompleted = (currentCycle !== '' && savedCycle === currentCycle);
              }

              validTasks.push(taskObj);
            });

            this.tasks = validTasks;

            // Если были удалены старые задачи, сразу перезаписываем очищенный список на диск
            if (needsDiskCleanup) {
              this.saveTasksToDisk(validTasks);
            }
          } else {
            this.tasks = [];
          }
          return preferences.get(AppStrings.PREFS_KEY_WEEKLY_HISTORY, '');
        });
      })
      .then((historyVal: dataPreferences.ValueType) => {
        const historyJson: string = historyVal as string;
        if (historyJson !== '') {
          this.weeklyHistory = JSON.parse(historyJson) as Array<WeeklyRecord>;
        } else {
          let initialScore = 0;
          this.tasks.forEach((t: Task) => {
            if (t.isCompleted) {
              initialScore += t.expPoints;
            }
          });
          this.weeklyHistory = [{ weekStart: currentMondayKey, score: initialScore }];
          this.saveWeeklyHistoryToDisk();
        }
        this.updateProgressStats();
        NotificationHelper.syncAllReminders(this.tasks);
      })
      .catch((err: Error) => {
        console.error('Ошибка при загрузке данных: ' + err.message);
      });
  }

  private saveTasksToDisk(tasksToSave: Array<Task>): void {
    dataPreferences.getPreferences(this.context, AppStrings.PREFERENCES_NAME)
      .then((preferences: dataPreferences.Preferences) => {
        const dtoList: Array<TaskDto> = tasksToSave.map((t: Task) => t.toDto());
        const jsonStr: string = JSON.stringify(dtoList);
        return preferences.put(AppStrings.PREFS_KEY_TASKS, jsonStr)
          .then(() => preferences.flush());
      })
      .catch((err: Error) => {
        console.error('Ошибка при сохранении задач: ' + err.message);
      });
  }

  private saveWeeklyHistoryToDisk(): void {
    dataPreferences.getPreferences(this.context, AppStrings.PREFERENCES_NAME)
      .then((preferences: dataPreferences.Preferences) => {
        const jsonStr: string = JSON.stringify(this.weeklyHistory);
        return preferences.put(AppStrings.PREFS_KEY_WEEKLY_HISTORY, jsonStr)
          .then(() => preferences.flush());
      })
      .catch((err: Error) => {
        console.error('Ошибка при сохранении истории рейтинга: ' + err.message);
      });
  }

  // Начисление заработанных XP в журнал текущей недели
  private addScoreToCurrentWeek(earnedXp: number): void {
    const currentKey = this.getMondayKey(new Date());
    let found = false;

    this.weeklyHistory = this.weeklyHistory.map((rec: WeeklyRecord): WeeklyRecord => {
      if (rec.weekStart === currentKey) {
        found = true;
        return { weekStart: rec.weekStart, score: rec.score + earnedXp };
      }
      return rec;
    });

    if (!found) {
      this.weeklyHistory.push({ weekStart: currentKey, score: earnedXp });
    }

    this.updateProgressStats();
    NotificationHelper.syncAllReminders(this.tasks);
    this.saveWeeklyHistoryToDisk();
  }

  // Расчет показателей: текущая неделя, прошлая неделя и средний балл
  private updateProgressStats(): void {
    const now = new Date();
    const currentKey = this.getMondayKey(now);

    const lastWeekDate = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 7);
    const lastWeekKey = this.getMondayKey(lastWeekDate);

    let currentScore = 0;
    let lastScore = 0;
    let totalSum = 0;

    // Убедимся, что запись для текущей недели существует в статистике
    const hasCurrent = this.weeklyHistory.some((r: WeeklyRecord) => r.weekStart === currentKey);
    if (!hasCurrent) {
      this.weeklyHistory.push({ weekStart: currentKey, score: 0 });
    }

    this.weeklyHistory.forEach((rec: WeeklyRecord) => {
      if (rec.weekStart === currentKey) {
        currentScore = rec.score;
      }
      if (rec.weekStart === lastWeekKey) {
        lastScore = rec.score;
      }
      totalSum += rec.score;
    });

    const avgScore = this.weeklyHistory.length > 0
      ? Math.round(totalSum / this.weeklyHistory.length)
      : 0;

    this.progress.currentWeekScore = currentScore;
    this.progress.lastWeekScore = lastScore;
    this.progress.averageScore = avgScore;
  }

  getFilteredTasks(): Array<Task> {
    const now = new Date();
    return this.tasks.filter((task: Task) => TaskScheduler.isTaskActiveNow(task, now));
  }

  toggleSelectTask(taskId: string): void {
    if (this.selectedTaskIds.includes(taskId)) {
      this.selectedTaskIds = this.selectedTaskIds.filter(id => id !== taskId);
    } else {
      this.selectedTaskIds = [...this.selectedTaskIds, taskId];
    }
  }

  showConfirmDialog(): void {
    AlertDialog.show({
      title: AppStrings.DIALOG_TITLE,
      message: AppStrings.DIALOG_MESSAGE,
      autoCancel: false,
      alignment: DialogAlignment.Bottom,
      offset: { dx: 0, dy: -20 },
      primaryButton: {
        value: AppStrings.DIALOG_NO,
        action: () => {
          this.selectedTaskIds = [];
        }
      },
      secondaryButton: {
        value: AppStrings.DIALOG_YES,
        action: () => {
          this.confirmCompleteTasks();
        }
      }
    });
  }

  private confirmCompleteTasks(): void {
    const now = new Date();
    let newlyEarnedXp = 0;

    this.tasks.forEach((task: Task) => {
      if (this.selectedTaskIds.includes(task.id) && !task.isCompleted) {
        const cycleKey = TaskScheduler.getActiveCycleKey(task, now);
        task.lastCompletedCycle = cycleKey !== '' ? cycleKey : TaskScheduler.formatDate(now);
        task.isCompleted = true;
        newlyEarnedXp += task.expPoints;
      }
    });

    this.selectedTaskIds = [];
    this.saveTasksToDisk(this.tasks);

    if (newlyEarnedXp > 0) {
      this.addScoreToCurrentWeek(newlyEarnedXp);
    }
  }

  getMotivationMessage(): string {
    let current: number = this.progress.currentWeekScore;
    let last: number = this.progress.lastWeekScore;
    let avg: number = this.progress.averageScore;

    if (current > last && current > avg) {
      return AppStrings.MOTIVATION_EXCELLENT;
    } else if (current >= last) {
      return AppStrings.MOTIVATION_GOOD;
    } else {
      return AppStrings.MOTIVATION_TRY_HARDER;
    }
  }

  build() {
    Column() {
      // 1. БЛОК РЕЙТИНГА И РЕАЛЬНОЙ СТАТИСТИКИ
      Column() {
        Text(AppStrings.RATING_HEADER)
          .fontSize(14)
          .fontColor(ThemeColors.TEXT_MUTED)

        Text(`${this.progress.currentWeekScore} XP`)
          .fontSize(36)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColors.PRIMARY)
          .margin({ top: 4, bottom: 6 })

        // Строка сравнения с прошлой неделей и средним баллом
        Text(`${AppStrings.STATS_LAST_WEEK}: ${this.progress.lastWeekScore} XP  •  ${AppStrings.STATS_AVERAGE}: ${this.progress.averageScore} XP`)
          .fontSize(12)
          .fontColor(ThemeColors.TEXT_MUTED)
          .margin({ bottom: 8 })

        Text(this.getMotivationMessage())
          .fontSize(14)
          .fontColor(this.progress.currentWeekScore >= this.progress.lastWeekScore ? ThemeColors.PROGRESS_UP : ThemeColors.PROGRESS_DOWN)
          .fontWeight(FontWeight.Medium)
          .textAlign(TextAlign.Center)
          .padding({ left: 16, right: 16 })
      }
      .width('100%')
      .padding(18)
      .backgroundColor(ThemeColors.BACKGROUND_HEADER)
      .borderRadius(16)
      .margin({ bottom: 15 })

      // 2. ЗАГОЛОВОК И КНОПКИ НАВИГАЦИИ
      Row({ space: 8 }) {
        Text(`${AppStrings.TODAY_TASKS_PREFIX} (${this.selectedDate})`)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColors.TEXT_MAIN)
          .layoutWeight(1)

        Button('📅', { type: ButtonType.Circle })
          .width(38)
          .height(38)
          .fontSize(18)
          .backgroundColor('#E8F1FF')
          .onClick(() => {
            router.pushUrl({ url: 'pages/CalendarPage' });
          })

        Button('+', { type: ButtonType.Circle })
          .width(38)
          .height(38)
          .fontSize(22)
          .backgroundColor(ThemeColors.PRIMARY)
          .fontColor('#FFFFFF')
          .onClick(() => {
            router.pushUrl({ url: 'pages/AddTaskPage' });
          })
      }
      .width('100%')
      .margin({ bottom: 10, top: 10 })

      // 3. СПИСОК АКТИВНЫХ ЗАДАЧ ИЛИ ЗАГЛУШКА
      if (this.getFilteredTasks().length === 0) {
        Column() {
          Text(AppStrings.EMPTY_TASKS_MESSAGE)
            .fontSize(15)
            .fontColor(ThemeColors.TEXT_LIGHT)
            .textAlign(TextAlign.Center)
            .lineHeight(22)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 12 }) {
          ForEach(this.getFilteredTasks(), (task: Task) => {
            ListItem() {
              TaskCardView({
                task: task,
                selectedTaskIds: this.selectedTaskIds,
                onSelect: (id: string) => this.toggleSelectTask(id)
              })
            }
          }, (task: Task): string => task.id)
        }
        .width('100%')
        .layoutWeight(1)
      }
      // 4. КНОПКА ПОДТВЕРЖДЕНИЯ ВЫПОЛНЕНИЯ
      Button(AppStrings.BTN_COMPLETE_SELECTED, { type: ButtonType.Capsule })
        .backgroundColor(ThemeColors.PRIMARY)
        .width('80%')
        .margin({ top: 16, bottom: 16 })
        .opacity(this.selectedTaskIds.length > 0 ? 1.0 : 0.4)
        .enabled(this.selectedTaskIds.length > 0)
        .onClick(() => {
          this.showConfirmDialog();
        })
    }
    .width('100%')
    .height('100%')
    .padding(16)
    .backgroundColor(ThemeColors.BACKGROUND_MAIN)
  }
}
@ComponentV2
struct TaskCardView {
  @Param @Require task: Task;
  @Param @Require selectedTaskIds: Array<string>;
  @Event onSelect: (id: string) => void = () => {};
  private getTaskTypeText(): string {
    switch (this.task.type) {
      case TaskType.SIMPLE:
        return AppStrings.TYPE_SIMPLE;
      case TaskType.LESSON:
        return AppStrings.TYPE_LESSON;
      case TaskType.TIME_BOUND:
        return AppStrings.TYPE_TIME_BOUND;
      case TaskType.DEADLINE:
        return AppStrings.TYPE_DEADLINE;
      default:
        return AppStrings.TYPE_UNKNOWN;
    }
  }
  private getRepeatTypeText(): string {
    switch (this.task.repeatType) {
      case RepeatType.ONCE:
        return AppStrings.REPEAT_ONCE;
      case RepeatType.WEEKLY:
        return AppStrings.REPEAT_WEEKLY;
      case RepeatType.BIWEEKLY:
        return AppStrings.REPEAT_BIWEEKLY;
      case RepeatType.MONTHLY:
        return AppStrings.REPEAT_MONTHLY;
      case RepeatType.YEARLY:
        return AppStrings.REPEAT_YEARLY;
      default:
        return AppStrings.REPEAT_ONCE;
    }
  }
  build() {
    Row() {
      if (this.task.isCompleted) {
        Text('✓')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColors.PROGRESS_UP)
          .margin({ right: 16, left: 5 })
      } else {
        Circle({ width: 20, height: 20 })
          .fill(this.selectedTaskIds.includes(this.task.id) ? ThemeColors.PRIMARY : '#Transparent')
          .stroke(ThemeColors.PRIMARY)
          .strokeWidth(2)
          .margin({ right: 16 })
          .onClick(() => {
            this.onSelect(this.task.id);
          })
      }
      Column() {
        Text(this.task.title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .decoration({
            type: this.task.isCompleted ? TextDecorationType.Underline : TextDecorationType.None
          })
          .fontColor(this.task.isCompleted ? ThemeColors.TEXT_LIGHT : ThemeColors.TEXT_MAIN)
        Text(`${this.getTaskTypeText()} (${this.getRepeatTypeText()})`)
        .fontSize(12)
          .fontColor(ThemeColors.TEXT_LIGHT)
          .margin({ top: 4 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => {
        router.pushUrl({
          url: 'pages/AddTaskPage',
          params: { taskId: this.task.id }
        });
      })
      Text(`+${this.task.expPoints} XP`)
      .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor(ThemeColors.XP_BONUS)
    }
    .width('100%')
    .padding(16)
    .backgroundColor((this.task.isCompleted || this.selectedTaskIds.includes(this.task.id)) ? ThemeColors.BACKGROUND_CARD_DONE : ThemeColors.BACKGROUND_CARD)
    .borderRadius(12)
  }
}