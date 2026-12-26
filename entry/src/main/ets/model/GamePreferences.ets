import { Context } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const FLUSH_DELAY_MS: number = 200;

export class PrefEntry {
  key: string;
  value: string;

  constructor(key: string, value: string) {
    this.key = key;
    this.value = value;
  }
}

/** The owner supplies its current snapshot. This class owns only Preferences I/O. */
export class GamePreferences {
  private store: preferences.Preferences | null = null;
  private unreadKeys: Set<string> = new Set<string>();
  private timer: number = -1;
  private dirty: boolean = false;
  private writeFailed: boolean = false;
  private pendingFlushes: number = 0;
  private writeSnapshot: () => void;

  constructor(writeSnapshot: () => void) { this.writeSnapshot = writeSnapshot; }

  isReady(): boolean {
    return this.store !== null;
  }

  open(context: Context, name: string): boolean {
    this.unreadKeys.clear();
    try {
      this.store = preferences.getPreferencesSync(context, { name: name });
      return true;
    } catch (e) {
      this.store = null;
      hilog.error(0x0000, 'LittleGames', 'Failed to open game preferences');
      return false;
    }
  }

  read(key: string): string {
    if (!this.store) { return ''; }
    try {
      const value = this.store.getSync(key, '');
      return typeof value === 'string' ? value : '';
    } catch (e) {
      this.unreadKeys.add(key);
      hilog.error(0x0000, 'LittleGames', 'Failed to read preferences key %{public}s; original value retained', key);
      return '';
    }
  }

  write(key: string, value: string): boolean {
    if (this.store && !this.unreadKeys.has(key)) {
      try {
        this.store.putSync(key, value);
      } catch (e) {
        this.writeFailed = true;
        this.dirty = true;
        hilog.error(0x0000, 'LittleGames', 'Failed to write preferences key %{public}s', key);
        return false;
      }
    }
    return true;
  }

  /** Write and synchronously flush a complete batch; roll back prior values on any failure. */
  commitBatch(entries: PrefEntry[]): boolean {
    if (!this.store) { return false; }
    const wasDirty: boolean = this.dirty;
    if (this.timer !== -1) { clearTimeout(this.timer); this.timer = -1; }
    const backup: PrefEntry[] = [];
    for (let i: number = 0; i < entries.length; i++) {
      const key: string = entries[i].key;
      try {
        const previous = this.store.getSync(key, '');
        backup.push(new PrefEntry(key, typeof previous === 'string' ? previous : ''));
      } catch (e) {
        if (wasDirty) { this.dirty = true; this.schedule(); }
        hilog.error(0x0000, 'LittleGames', 'Failed to backup preferences key %{public}s before commit', key);
        return false;
      }
    }
    const writtenPrev: PrefEntry[] = [];
    try {
      for (let i: number = 0; i < entries.length; i++) {
        this.store.putSync(entries[i].key, entries[i].value);
        writtenPrev.push(backup[i]);
      }
      this.store.flushSync();
    } catch (e) {
      hilog.error(0x0000, 'LittleGames', 'Batch commit failed; rolling back preferences');
      for (let i: number = writtenPrev.length - 1; i >= 0; i--) {
        try {
          this.store.putSync(writtenPrev[i].key, writtenPrev[i].value);
        } catch (rollbackErr) {
          hilog.error(0x0000, 'LittleGames', 'Failed to roll back preferences key %{public}s', writtenPrev[i].key);
        }
      }
      if (writtenPrev.length > 0) {
        try {
          this.store.flushSync();
        } catch (rollbackFlushErr) {
          hilog.error(0x0000, 'LittleGames', 'Failed to flush rolled back preferences');
        }
      }
      if (wasDirty) { this.dirty = true; this.schedule(); }
      return false;
    }
    for (let i: number = 0; i < entries.length; i++) {
      this.unreadKeys.delete(entries[i].key);
    }
    this.writeFailed = false;
    this.dirty = false;
    return true;
  }

  /** An explicit reset may replace a value we could not read at startup. */
  allowOverwrite(key: string): void { this.unreadKeys.delete(key); }

  schedule(): void {
    this.dirty = true;
    if (!this.store) { return; }
    if (this.timer !== -1) { clearTimeout(this.timer); }
    this.timer = setTimeout(() => {
      this.timer = -1;
      this.persist(false);
    }, FLUSH_DELAY_MS);
  }

  flushNow(changed: boolean = false): boolean {
    if (changed) { this.dirty = true; }
    if (this.timer !== -1) { clearTimeout(this.timer); this.timer = -1; }
    return this.persist(true);
  }

  private persist(sync: boolean): boolean {
    if (!this.store) { return false; }
    if (!this.dirty && (!sync || this.pendingFlushes === 0)) { return true; }
    try {
      if (this.dirty) {
        this.writeFailed = false;
        this.writeSnapshot();
        this.dirty = this.writeFailed;
      }
      if (sync) {
        this.store.flushSync();
        return !this.writeFailed;
      } else {
        const flush = this.store.flush();
        this.pendingFlushes++;
        flush.then(() => { this.pendingFlushes--; }).catch((err: BusinessError) => {
          this.pendingFlushes--;
          this.dirty = true;
          hilog.error(0x0000, 'LittleGames', 'Failed to flush preferences: %{public}d', err.code);
        });
        return !this.writeFailed;
      }
    } catch (e) {
      this.dirty = true;
      hilog.error(0x0000, 'LittleGames', 'Failed to persist game data');
      return false;
    }
  }
}
