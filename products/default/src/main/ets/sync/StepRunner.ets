import { hilog } from '@kit.PerformanceAnalysisKit';
import { SignInRequiredError } from '../google/GoogleAuth';
import { HttpError } from '../util/Http';

export interface SyncOutcome {
  done: number;
  failed: number;
  firstError: string;
}

export type Progress = (done: number, total: number) => void;

interface CodedError {
  code?: number;
}

/**
 * Runs the writes of a sync one by one. A failing record is counted and
 * skipped; errors that would make every further step fail stop the run.
 */
export class StepRunner {
  readonly outcome: SyncOutcome = { done: 0, failed: 0, firstError: '' };
  private readonly total: number;
  private readonly progress: Progress;
  private readonly offset: number;

  constructor(total: number, progress: Progress, offset: number = 0) {
    this.total = total;
    this.progress = progress;
    this.offset = offset;
  }

  async step(action: () => Promise<void>): Promise<void> {
    try {
      await action();
      this.outcome.done++;
    } catch (e) {
      const error: Error = e as Error;
      const code: string = ((e as CodedError).code ?? '').toString();
      const fatal: boolean = e instanceof SignInRequiredError || (e instanceof HttpError && e.status === 401) ||
        (!(e instanceof HttpError) && code.startsWith('2300')) || code === '201';
      if (fatal) {
        throw error;
      }
      this.outcome.failed++;
      if (this.outcome.firstError === '') {
        this.outcome.firstError = error.message;
      }
      hilog.error(0x0001, 'ContactSync', 'Sync step failed: %{private}s', error.message);
    }
    this.progress(this.offset + this.outcome.done + this.outcome.failed, this.total);
  }
}

export function addOutcome(total: SyncOutcome, part: SyncOutcome): void {
  total.done += part.done;
  total.failed += part.failed;
  if (total.firstError === '') {
    total.firstError = part.firstError;
  }
}
