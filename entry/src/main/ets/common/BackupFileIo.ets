import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { MAX_BACKUP_JSON_LENGTH, utf8ByteLength } from '../model/GameData';

export class BackupFileReadResult {
  ok: boolean;
  errorCode: string;
  content: string;

  constructor(ok: boolean, errorCode: string, content: string) {
    this.ok = ok;
    this.errorCode = errorCode;
    this.content = content;
  }
}

export class BackupFileWriteResult {
  ok: boolean;
  errorCode: string;

  constructor(ok: boolean, errorCode: string) {
    this.ok = ok;
    this.errorCode = errorCode;
  }
}

const READ_CHUNK_SIZE: number = 16384;

export class BackupFileIo {
  static writeBackupFile(uri: string, json: string, maxBytes: number = MAX_BACKUP_JSON_LENGTH): BackupFileWriteResult {
    if (json.length === 0 || utf8ByteLength(json) > maxBytes) {
      return new BackupFileWriteResult(false, 'too_large');
    }
    let bytes: Uint8Array;
    try {
      const encoder: util.TextEncoder = new util.TextEncoder();
      bytes = encoder.encodeInto(json);
    } catch (e) {
      hilog.error(0x0000, 'LittleGames', 'Failed to encode backup JSON');
      return new BackupFileWriteResult(false, 'encode_failed');
    }
    if (bytes.byteLength === 0 || bytes.byteLength > maxBytes) {
      return new BackupFileWriteResult(false, 'too_large');
    }
    let file: fileIo.File;
    try {
      file = fileIo.openSync(uri, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
    } catch (e) {
      hilog.error(0x0000, 'LittleGames', 'Failed to open backup file for write');
      return new BackupFileWriteResult(false, 'write_failed');
    }
    try {
      let writtenTotal: number = 0;
      while (writtenTotal < bytes.byteLength) {
        const remaining: ArrayBuffer = bytes.buffer.slice(
          bytes.byteOffset + writtenTotal,
          bytes.byteOffset + bytes.byteLength
        );
        const written: number = fileIo.writeSync(file.fd, remaining);
        if (typeof written !== 'number' || !Number.isInteger(written) || written <= 0) {
          return new BackupFileWriteResult(false, 'write_failed');
        }
        writtenTotal += written;
      }
      fileIo.fsyncSync(file.fd);
      return new BackupFileWriteResult(true, '');
    } catch (e) {
      hilog.error(0x0000, 'LittleGames', 'Failed to write or fsync backup file');
      return new BackupFileWriteResult(false, 'write_failed');
    } finally {
      try {
        fileIo.closeSync(file.fd);
      } catch (closeErr) {
        hilog.error(0x0000, 'LittleGames', 'Failed to close backup file after write');
      }
    }
  }

  static readBackupFile(uri: string, maxBytes: number = MAX_BACKUP_JSON_LENGTH): BackupFileReadResult {
    let file: fileIo.File;
    try {
      file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
    } catch (e) {
      hilog.error(0x0000, 'LittleGames', 'Failed to open backup file for read');
      return new BackupFileReadResult(false, 'read_failed', '');
    }
    try {
      try {
        const stat: fileIo.Stat = fileIo.statSync(file.fd);
        if (stat.size > maxBytes) {
          return new BackupFileReadResult(false, 'too_large', '');
        }
      } catch (statErr) {
        // Virtual picker URIs may not always report stat size; fall back to bounded streaming read.
      }
      const chunks: Uint8Array[] = [];
      let totalBytes: number = 0;
      const chunkBuf: ArrayBuffer = new ArrayBuffer(READ_CHUNK_SIZE);
      while (true) {
        const readCount: number = fileIo.readSync(file.fd, chunkBuf);
        if (typeof readCount !== 'number' || !Number.isInteger(readCount) || readCount < 0) {
          return new BackupFileReadResult(false, 'read_failed', '');
        }
        if (readCount === 0) { break; }
        totalBytes += readCount;
        if (totalBytes > maxBytes) {
          return new BackupFileReadResult(false, 'too_large', '');
        }
        const part: Uint8Array = new Uint8Array(readCount);
        part.set(new Uint8Array(chunkBuf, 0, readCount));
        chunks.push(part);
      }
      if (totalBytes === 0) {
        return new BackupFileReadResult(false, 'empty', '');
      }
      const merged: Uint8Array = new Uint8Array(totalBytes);
      let offset: number = 0;
      for (let i: number = 0; i < chunks.length; i++) {
        merged.set(chunks[i], offset);
        offset += chunks[i].byteLength;
      }
      let text: string = '';
      try {
        const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { fatal: true, ignoreBOM: false });
        text = decoder.decodeToString(merged);
      } catch (decodeErr) {
        return new BackupFileReadResult(false, 'invalid_encoding', '');
      }
      if (text.length === 0) {
        return new BackupFileReadResult(false, 'empty', '');
      }
      if (text.length > maxBytes) {
        return new BackupFileReadResult(false, 'too_large', '');
      }
      return new BackupFileReadResult(true, '', text);
    } catch (e) {
      hilog.error(0x0000, 'LittleGames', 'Failed to read backup file');
      return new BackupFileReadResult(false, 'read_failed', '');
    } finally {
      try {
        fileIo.closeSync(file.fd);
      } catch (closeErr) {
        hilog.error(0x0000, 'LittleGames', 'Failed to close backup file after read');
      }
    }
  }
}
