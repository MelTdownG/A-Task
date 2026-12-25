import { router } from '@kit.ArkUI';
import dataPreferences from '@ohos.data.preferences';
import { common } from '@kit.AbilityKit';
import { ThemeColors } from './ThemeColors';
import { AppStrings } from './AppStrings';
import { Task, TaskDto, TaskType, RepeatType } from './TaskModels';

interface RouteParams {
  taskId?: string;
}

@Entry
@ComponentV2
struct AddTaskPage {
  @Local title: string = '';
  @Local selectedType: TaskType = TaskType.SIMPLE;
  @Local selectedRepeat: RepeatType = RepeatType.ONCE;
  @Local importance: number = 5;

  @Local startDateStr: string = '';
  @Local endDateStr: string = '';
  @Local startTimeStr: string = '';
  @Local endTimeStr: string = '';

  // Флаг режима редактирования
  @Local isEditMode: boolean = false;
  private editingTaskId: string = '';
  private editingIsCompleted: boolean = false;

  private startDateObj: Date = new Date();
  private endDateObj: Date = new Date();
  private startTimeObj: Date = new Date();
  private endTimeObj: Date = new Date();

  private context = getContext(this) as common.UIAbilityContext;

  private editingLastCompletedCycle: string = '';

  aboutToAppear(): void {
    const now = new Date();
    this.startDateObj = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    this.endDateObj = new Date(now.getFullYear(), now.getMonth(), now.getDate());

    this.startTimeObj = new Date();
    this.startTimeObj.setHours(now.getHours(), 0, 0, 0);

    this.endTimeObj = new Date();
    this.endTimeObj.setHours(now.getHours() + 1, 0, 0, 0);

    this.startDateStr = this.formatDate(this.startDateObj);
    this.endDateStr = this.formatDate(this.endDateObj);
    this.startTimeStr = this.formatTime(this.startTimeObj);
    this.endTimeStr = this.formatTime(this.endTimeObj);

    // Проверяем, передан ли ID задачи для редактирования
    const params = router.getParams() as RouteParams | undefined;
    if (params && params.taskId) {
      this.isEditMode = true;
      this.editingTaskId = params.taskId;
      this.loadTaskForEditing(params.taskId);
    }
  }

  private loadTaskForEditing(taskId: string): void {
    dataPreferences.getPreferences(this.context, AppStrings.PREFERENCES_NAME)
      .then((preferences: dataPreferences.Preferences) => {
        return preferences.get(AppStrings.PREFS_KEY_TASKS, '');
      })
      .then((value: dataPreferences.ValueType) => {
        const jsonStr: string = value as string;
        if (jsonStr !== '') {
          const allTasks = JSON.parse(jsonStr) as Array<TaskDto>;
          const found = allTasks.find((t: TaskDto) => t.id === taskId);
          if (found) {
            this.title = found.title;
            this.selectedType = found.type;
            this.selectedRepeat = found.repeatType;
            this.importance = found.importance
            this.editingLastCompletedCycle = found.lastCompletedCycle ?? (found.isCompleted ? 'legacy' : '');

            // Разбираем сохраненные строки даты и времени обратно в поля
            const startParts = found.startDateStr.split(' ');
            this.startDateStr = startParts[0];
            this.startDateObj = this.parseDateOnly(startParts[0]);
            if (startParts.length > 1) {
              this.startTimeStr = startParts[1];
              this.startTimeObj = this.parseTimeOnly(startParts[1]);
            }

            const endParts = found.endDateStr.split(' ');
            this.endDateStr = endParts[0];
            this.endDateObj = this.parseDateOnly(endParts[0]);
            if (endParts.length > 1) {
              this.endTimeStr = endParts[1];
              this.endTimeObj = this.parseTimeOnly(endParts[1]);
            }
          }
        }
      });
  }

  private parseDateOnly(dateStr: string): Date {
    const p = dateStr.split('-');
    return new Date(parseInt(p[0], 10), parseInt(p[1], 10) - 1, parseInt(p[2], 10));
  }

  private parseTimeOnly(timeStr: string): Date {
    const p = timeStr.split(':');
    const d = new Date();
    d.setHours(parseInt(p[0], 10), parseInt(p[1], 10), 0, 0);
    return d;
  }

  private formatDate(d: Date): string {
    const year = d.getFullYear();
    const month = (d.getMonth() + 1).toString().padStart(2, '0');
    const day = d.getDate().toString().padStart(2, '0');
    return `${year}-${month}-${day}`;
  }

  private formatTime(d: Date): string {
    const hours = d.getHours().toString().padStart(2, '0');
    const minutes = d.getMinutes().toString().padStart(2, '0');
    return `${hours}:${minutes}`;
  }

  private applySelectedDate(isStart: boolean, value: Date): void {
    const cleanDate = new Date(value.getFullYear(), value.getMonth(), value.getDate());
    if (isStart) {
      this.startDateObj = cleanDate;
      this.startDateStr = this.formatDate(cleanDate);

      if (this.endDateObj.getTime() < cleanDate.getTime()) {
        this.endDateObj = cleanDate;
        this.endDateStr = this.formatDate(cleanDate);
      }
    } else {
      this.endDateObj = cleanDate;
      this.endDateStr = this.formatDate(cleanDate);
    }
  }

  private openDatePicker(isStart: boolean): void {
    DatePickerDialog.show({
      start: new Date('2024-01-01'),
      end: new Date('2035-12-31'),
      selected: isStart ? this.startDateObj : this.endDateObj,
      onDateAccept: (value: Date) => {
        this.applySelectedDate(isStart, value);
      }
    });
  }

  private openTimePicker(isStart: boolean): void {
    TimePickerDialog.show({
      selected: isStart ? this.startTimeObj : this.endTimeObj,
      useMilitaryTime: true,
      onAccept: (value: TimePickerResult) => {
        const h = value.hour !== undefined ? value.hour : 0;
        const m = value.minute !== undefined ? value.minute : 0;

        const cleanTime = new Date();
        cleanTime.setHours(h, m, 0, 0);

        if (isStart) {
          this.startTimeObj = cleanTime;
          this.startTimeStr = this.formatTime(cleanTime);
        } else {
          this.endTimeObj = cleanTime;
          this.endTimeStr = this.formatTime(cleanTime);
        }
      }
    });
  }

  private saveTaskAndReturn(): void {
    if (this.title.trim() === '') {
      return;
    }

    let finalStartStr = '';
    let finalEndStr = '';

    switch (this.selectedType) {
      case TaskType.SIMPLE:
        finalStartStr = this.startDateStr;
        finalEndStr = this.startDateStr;
        break;
      case TaskType.LESSON:
        finalStartStr = `${this.startDateStr} ${this.startTimeStr}`;
        finalEndStr = `${this.startDateStr} ${this.endTimeStr}`;
        break;
      case TaskType.TIME_BOUND:
        finalStartStr = `${this.startDateStr} ${this.startTimeStr}`;
        finalEndStr = `${this.endDateStr} ${this.endTimeStr}`;
        break;
      case TaskType.DEADLINE:
        finalStartStr = `${this.formatDate(new Date())} 00:00`;
        finalEndStr = `${this.endDateStr} ${this.endTimeStr}`;
        break;
    }

    const taskObj = new Task(
      this.isEditMode ? this.editingTaskId : Date.now().toString(),
      this.title.trim(),
      this.selectedType,
      this.selectedRepeat,
      this.importance,
      finalStartStr,
      finalEndStr,
      this.isEditMode ? this.editingLastCompletedCycle : ''
    );

    dataPreferences.getPreferences(this.context, AppStrings.PREFERENCES_NAME)
      .then((preferences: dataPreferences.Preferences) => {
        return preferences.get(AppStrings.PREFS_KEY_TASKS, '').then((value: dataPreferences.ValueType) => {
          const jsonStr: string = value as string;
          let existingTasks: Array<TaskDto> = [];
          if (jsonStr !== '') {
            existingTasks = JSON.parse(jsonStr) as Array<TaskDto>;
          }

          if (this.isEditMode) {
            // Заменяем отредактированную задачу
            existingTasks = existingTasks.map((t: TaskDto): TaskDto => t.id === this.editingTaskId ? taskObj.toDto() : t);
          } else {
            // Добавляем новую задачу
            existingTasks.push(taskObj.toDto());
          }

          return preferences.put(AppStrings.PREFS_KEY_TASKS, JSON.stringify(existingTasks))
            .then(() => preferences.flush());
        });
      })
      .then(() => {
        router.back();
      })
      .catch((err: Error) => {
        console.error('Ошибка сохранения задачи: ' + err.message);
      });
  }

  private confirmDeleteTask(): void {
    AlertDialog.show({
      title: AppStrings.DELETE_DIALOG_TITLE,
      message: AppStrings.DELETE_DIALOG_MESSAGE,
      autoCancel: true,
      alignment: DialogAlignment.Bottom,
      offset: { dx: 0, dy: -20 },
      primaryButton: {
        value: AppStrings.DIALOG_NO,
        action: () => {}
      },
      secondaryButton: {
        value: AppStrings.DIALOG_YES,
        fontColor: ThemeColors.PROGRESS_DOWN,
        action: () => {
          this.deleteTaskAndReturn();
        }
      }
    });
  }

  private deleteTaskAndReturn(): void {
    dataPreferences.getPreferences(this.context, AppStrings.PREFERENCES_NAME)
      .then((preferences: dataPreferences.Preferences) => {
        return preferences.get(AppStrings.PREFS_KEY_TASKS, '').then((value: dataPreferences.ValueType) => {
          const jsonStr: string = value as string;
          if (jsonStr !== '') {
            let existingTasks = JSON.parse(jsonStr) as Array<TaskDto>;
            existingTasks = existingTasks.filter((t: TaskDto) => t.id !== this.editingTaskId);
            return preferences.put(AppStrings.PREFS_KEY_TASKS, JSON.stringify(existingTasks))
              .then(() => preferences.flush());
          }
          return Promise.resolve();
        });
      })
      .then(() => {
        router.back();
      });
  }

  build() {
    Column() {
      // Верхняя панель навигации
      Row() {
        Button(AppStrings.BTN_CANCEL, { type: ButtonType.Normal })
          .backgroundColor('#Transparent')
          .fontColor(ThemeColors.PRIMARY)
          .onClick(() => {
            router.back();
          })

        Text(this.isEditMode ? AppStrings.EDIT_PAGE_TITLE : AppStrings.ADD_PAGE_TITLE)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeColors.TEXT_MAIN)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .margin({ right: 60 })
      }
      .width('100%')
      .margin({ bottom: 16 })
      Scroll() {
        Column() {
          TextInput({ placeholder: AppStrings.INPUT_TITLE_PLACEHOLDER, text: this.title })
            .backgroundColor(ThemeColors.BACKGROUND_CARD)
            .borderRadius(12)
            .padding(14)
            .margin({ bottom: 16 })
            .onChange((value: string) => {
              this.title = value;
            })
          Text(AppStrings.LABEL_TASK_TYPE)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColors.TEXT_MUTED)
            .width('100%')
            .margin({ bottom: 8 })
          Row({ space: 8 }) {
            this.TypeChip(AppStrings.TYPE_SIMPLE, TaskType.SIMPLE)
            this.TypeChip(AppStrings.TYPE_LESSON, TaskType.LESSON)
          }
          .width('100%')
          .margin({ bottom: 8 })
          Row({ space: 8 }) {
            this.TypeChip(AppStrings.TYPE_TIME_BOUND, TaskType.TIME_BOUND)
            this.TypeChip(AppStrings.TYPE_DEADLINE, TaskType.DEADLINE)
          }
          .width('100%')
          .margin({ bottom: 16 })
          Text(AppStrings.LABEL_REPEAT_TYPE)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeColors.TEXT_MUTED)
            .width('100%')
            .margin({ bottom: 8 })
          Flex({ wrap: FlexWrap.Wrap }) {
            this.RepeatChip(AppStrings.REPEAT_ONCE, RepeatType.ONCE)
            this.RepeatChip(AppStrings.REPEAT_WEEKLY, RepeatType.WEEKLY)
            this.RepeatChip(AppStrings.REPEAT_BIWEEKLY, RepeatType.BIWEEKLY)
            this.RepeatChip(AppStrings.REPEAT_MONTHLY, RepeatType.MONTHLY)
            this.RepeatChip(AppStrings.REPEAT_YEARLY, RepeatType.YEARLY)
          }
          .width('100%')
          .margin({ bottom: 16 })
          Row() {
            Text(`${AppStrings.LABEL_IMPORTANCE}: ${this.importance} (+${this.importance * 5} XP)`)
            .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(ThemeColors.TEXT_MAIN)
          }
          .width('100%')
          .margin({ bottom: 4 })
          Slider({ value: this.importance, min: 0, max: 10, step: 1 })
            .selectedColor(ThemeColors.PRIMARY)
            .margin({ bottom: 16 })
            .onChange((value: number) => {
              this.importance = Math.round(value);
            })
          // БЛОК ВЫБОРА ДАТЫ И ВРЕМЕНИ
          if (this.selectedType === TaskType.SIMPLE) {
            Row() {
              Text(AppStrings.LABEL_CHOOSE_DATE).fontSize(14).fontColor(ThemeColors.TEXT_MAIN).layoutWeight(1)
              Button(this.startDateStr, { type: ButtonType.Normal })
                .backgroundColor('#E8F1FF').fontColor(ThemeColors.PRIMARY).fontWeight(FontWeight.Medium)
                .borderRadius(8).padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { this.openDatePicker(true); })
            }
            .width('100%').padding(12).backgroundColor(ThemeColors.BACKGROUND_CARD).borderRadius(12).margin({ bottom: 10 })
          }
          if (this.selectedType === TaskType.LESSON) {
            Row() {
              Text(AppStrings.LABEL_CHOOSE_DATE).fontSize(14).fontColor(ThemeColors.TEXT_MAIN).layoutWeight(1)
              Button(this.startDateStr, { type: ButtonType.Normal })
                .backgroundColor('#E8F1FF').fontColor(ThemeColors.PRIMARY).fontWeight(FontWeight.Medium)
                .borderRadius(8).padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { this.openDatePicker(true); })
            }
            .width('100%').padding(12).backgroundColor(ThemeColors.BACKGROUND_CARD).borderRadius(12).margin({ bottom: 10 })
            Row() {
              Text(AppStrings.LABEL_START_TIME).fontSize(14).fontColor(ThemeColors.TEXT_MAIN).layoutWeight(1)
              Button(this.startTimeStr, { type: ButtonType.Normal })
                .backgroundColor('#E8F1FF').fontColor(ThemeColors.PRIMARY).fontWeight(FontWeight.Medium)
                .borderRadius(8).padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { this.openTimePicker(true); })
            }
            .width('100%').padding(12).backgroundColor(ThemeColors.BACKGROUND_CARD).borderRadius(12).margin({ bottom: 10 })
            Row() {
              Text(AppStrings.LABEL_END_TIME).fontSize(14).fontColor(ThemeColors.TEXT_MAIN).layoutWeight(1)
              Button(this.endTimeStr, { type: ButtonType.Normal })
                .backgroundColor('#E8F1FF').fontColor(ThemeColors.PRIMARY).fontWeight(FontWeight.Medium)
                .borderRadius(8).padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { this.openTimePicker(false); })
            }
            .width('100%').padding(12).backgroundColor(ThemeColors.BACKGROUND_CARD).borderRadius(12).margin({ bottom: 10 })
          }
          if (this.selectedType === TaskType.TIME_BOUND) {
            Row() {
              Text(AppStrings.LABEL_CHOOSE_START_DATE).fontSize(14).fontColor(ThemeColors.TEXT_MAIN).layoutWeight(1)
              Button(this.startDateStr, { type: ButtonType.Normal })
                .backgroundColor('#E8F1FF').fontColor(ThemeColors.PRIMARY).fontWeight(FontWeight.Medium)
                .borderRadius(8).padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { this.openDatePicker(true); })
            }
            .width('100%').padding(12).backgroundColor(ThemeColors.BACKGROUND_CARD).borderRadius(12).margin({ bottom: 10 })
            Row() {
              Text(AppStrings.LABEL_START_TIME).fontSize(14).fontColor(ThemeColors.TEXT_MAIN).layoutWeight(1)
              Button(this.startTimeStr, { type: ButtonType.Normal })
                .backgroundColor('#E8F1FF').fontColor(ThemeColors.PRIMARY).fontWeight(FontWeight.Medium)
                .borderRadius(8).padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { this.openTimePicker(true); })
            }
            .width('100%').padding(12).backgroundColor(ThemeColors.BACKGROUND_CARD).borderRadius(12).margin({ bottom: 10 })
            Row() {
              Text(AppStrings.LABEL_CHOOSE_END_DATE).fontSize(14).fontColor(ThemeColors.TEXT_MAIN).layoutWeight(1)
              Button(this.endDateStr, { type: ButtonType.Normal })
                .backgroundColor('#E8F1FF').fontColor(ThemeColors.PRIMARY).fontWeight(FontWeight.Medium)
                .borderRadius(8).padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { this.openDatePicker(false); })
            }
            .width('100%').padding(12).backgroundColor(ThemeColors.BACKGROUND_CARD).borderRadius(12).margin({ bottom: 10 })
            Row() {
              Text(AppStrings.LABEL_END_TIME).fontSize(14).fontColor(ThemeColors.TEXT_MAIN).layoutWeight(1)
              Button(this.endTimeStr, { type: ButtonType.Normal })
                .backgroundColor('#E8F1FF').fontColor(ThemeColors.PRIMARY).fontWeight(FontWeight.Medium)
                .borderRadius(8).padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { this.openTimePicker(false); })
            }
            .width('100%').padding(12).backgroundColor(ThemeColors.BACKGROUND_CARD).borderRadius(12).margin({ bottom: 10 })
          }
          if (this.selectedType === TaskType.DEADLINE) {
            Row() {
              Text(AppStrings.LABEL_CHOOSE_DEADLINE).fontSize(14).fontColor(ThemeColors.TEXT_MAIN).layoutWeight(1)
              Button(this.endDateStr, { type: ButtonType.Normal })
                .backgroundColor('#E8F1FF').fontColor(ThemeColors.PRIMARY).fontWeight(FontWeight.Medium)
                .borderRadius(8).padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { this.openDatePicker(false); })
            }
            .width('100%').padding(12).backgroundColor(ThemeColors.BACKGROUND_CARD).borderRadius(12).margin({ bottom: 10 })
            Row() {
              Text(AppStrings.LABEL_END_TIME).fontSize(14).fontColor(ThemeColors.TEXT_MAIN).layoutWeight(1)
              Button(this.endTimeStr, { type: ButtonType.Normal })
                .backgroundColor('#E8F1FF').fontColor(ThemeColors.PRIMARY).fontWeight(FontWeight.Medium)
                .borderRadius(8).padding({ left: 14, right: 14, top: 8, bottom: 8 })
                .onClick(() => { this.openTimePicker(false); })
            }
            .width('100%').padding(12).backgroundColor(ThemeColors.BACKGROUND_CARD).borderRadius(12).margin({ bottom: 10 })
          }
          // Кнопка удаления задачи (показывается только в режиме редактирования)
          if (this.isEditMode) {
            Button(AppStrings.BTN_DELETE_TASK, { type: ButtonType.Capsule })
              .backgroundColor('#FFEBEE')
              .fontColor(ThemeColors.PROGRESS_DOWN)
              .width('85%')
              .margin({ top: 12, bottom: 12 })
              .onClick(() => {
                this.confirmDeleteTask();
              })
          }
        }
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      // Кнопка сохранения
      Button(this.isEditMode ? AppStrings.BTN_UPDATE_TASK : AppStrings.BTN_SAVE_TASK, { type: ButtonType.Capsule })
        .backgroundColor(ThemeColors.PRIMARY)
        .width('85%')
        .margin({ top: 12, bottom: 8 })
        .opacity(this.title.trim() !== '' ? 1.0 : 0.4)
        .enabled(this.title.trim() !== '')
        .onClick(() => {
          this.saveTaskAndReturn();
        })
    }
    .width('100%')
    .height('100%')
    .padding(16)
    .backgroundColor(ThemeColors.BACKGROUND_MAIN)
  }
  @Builder
  TypeChip(label: string, typeValue: TaskType) {
    Button(label, { type: ButtonType.Capsule })
      .fontSize(13)
      .height(34)
      .layoutWeight(1)
      .backgroundColor(this.selectedType === typeValue ? ThemeColors.PRIMARY : ThemeColors.BACKGROUND_CARD)
      .fontColor(this.selectedType === typeValue ? '#FFFFFF' : ThemeColors.TEXT_MAIN)
      .onClick(() => {
        this.selectedType = typeValue;
      })
  }
  @Builder
  RepeatChip(label: string, repeatValue: RepeatType) {
    Button(label, { type: ButtonType.Capsule })
      .fontSize(12)
      .height(32)
      .margin({ right: 6, bottom: 6 })
      .backgroundColor(this.selectedRepeat === repeatValue ? ThemeColors.PRIMARY : ThemeColors.BACKGROUND_CARD)
      .fontColor(this.selectedRepeat === repeatValue ? '#FFFFFF' : ThemeColors.TEXT_MAIN)
      .onClick(() => {
        this.selectedRepeat = repeatValue;
      })
  }
}