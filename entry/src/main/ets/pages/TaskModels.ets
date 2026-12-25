export enum TaskType {
  SIMPLE = 'SIMPLE',
  LESSON = 'LESSON',
  TIME_BOUND = 'TIME_BOUND',
  DEADLINE = 'DEADLINE'
}

export enum RepeatType {
  ONCE = 'ONCE',
  WEEKLY = 'WEEKLY',
  BIWEEKLY = 'BIWEEKLY',
  MONTHLY = 'MONTHLY',
  YEARLY = 'YEARLY'
}

export interface TaskDto {
  id: string;
  title: string;
  type: TaskType;
  repeatType: RepeatType;
  importance: number;
  startDateStr: string;
  endDateStr: string;
  lastCompletedCycle?: string;
  isCompleted?: boolean; // Оставлено для обратной совместимости со старыми записями на диске
}

@ObservedV2
export class Task {
  public id: string;
  public title: string;
  public type: TaskType;
  public repeatType: RepeatType;
  public importance: number;
  public startDateStr: string;
  public endDateStr: string;
  public lastCompletedCycle: string;
  @Trace public isCompleted: boolean;
  public expPoints: number;

  constructor(
    id: string,
    title: string,
    type: TaskType,
    repeatType: RepeatType,
    importance: number,
    startDateStr: string,
    endDateStr: string,
    lastCompletedCycle: string = ''
  ) {
    this.id = id;
    this.title = title;
    this.type = type;
    this.repeatType = repeatType;
    this.importance = importance;
    this.startDateStr = startDateStr;
    this.endDateStr = endDateStr;
    this.lastCompletedCycle = lastCompletedCycle;
    this.isCompleted = false;
    this.expPoints = importance * 5;
  }

  public toDto(): TaskDto {
    return {
      id: this.id,
      title: this.title,
      type: this.type,
      repeatType: this.repeatType,
      importance: this.importance,
      startDateStr: this.startDateStr,
      endDateStr: this.endDateStr,
      lastCompletedCycle: this.lastCompletedCycle
    };
  }
}

@ObservedV2
export class WeeklyProgress {
  @Trace public currentWeekScore: number;
  @Trace public lastWeekScore: number;
  @Trace public averageScore: number;

  constructor(current: number, last: number, avg: number) {
    this.currentWeekScore = current;
    this.lastWeekScore = last;
    this.averageScore = avg;
  }
}