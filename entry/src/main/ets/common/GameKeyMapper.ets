/** Pure keyboard mapping using official OpenHarmony multimodalInput KeyCode integers. */
export enum GameKeyAction {
  NONE,
  UP,
  DOWN,
  LEFT,
  RIGHT,
  CONFIRM,
  PAUSE,
  UNDO,
  ROTATE_CW,
  ROTATE_CCW,
  HOLD,
  NOTE_TOGGLE,
  ERASE
}

const KEYCODE_1: number = 2001;
const KEYCODE_9: number = 2009;
const KEYCODE_DPAD_UP: number = 2012;
const KEYCODE_DPAD_DOWN: number = 2013;
const KEYCODE_DPAD_LEFT: number = 2014;
const KEYCODE_DPAD_RIGHT: number = 2015;
const KEYCODE_DPAD_CENTER: number = 2016;
const KEYCODE_A: number = 2017;
const KEYCODE_C: number = 2019;
const KEYCODE_D: number = 2020;
const KEYCODE_N: number = 2030;
const KEYCODE_P: number = 2032;
const KEYCODE_S: number = 2035;
const KEYCODE_W: number = 2039;
const KEYCODE_X: number = 2040;
const KEYCODE_Z: number = 2042;
const KEYCODE_SPACE: number = 2050;
const KEYCODE_ENTER: number = 2054;
const KEYCODE_DEL: number = 2055;
const KEYCODE_FORWARD_DEL: number = 2071;

export function mapGameKey(keyCode: number): GameKeyAction {
  switch (keyCode) {
    case KEYCODE_DPAD_UP:
    case KEYCODE_W:
      return GameKeyAction.UP;
    case KEYCODE_DPAD_DOWN:
    case KEYCODE_S:
      return GameKeyAction.DOWN;
    case KEYCODE_DPAD_LEFT:
    case KEYCODE_A:
      return GameKeyAction.LEFT;
    case KEYCODE_DPAD_RIGHT:
    case KEYCODE_D:
      return GameKeyAction.RIGHT;
    case KEYCODE_SPACE:
    case KEYCODE_ENTER:
    case KEYCODE_DPAD_CENTER:
      return GameKeyAction.CONFIRM;
    case KEYCODE_P:
      return GameKeyAction.PAUSE;
    case KEYCODE_Z:
      return GameKeyAction.UNDO;
    case KEYCODE_X:
      return GameKeyAction.ROTATE_CW;
    case KEYCODE_C:
      return GameKeyAction.HOLD;
    case KEYCODE_N:
      return GameKeyAction.NOTE_TOGGLE;
    case KEYCODE_DEL:
    case KEYCODE_FORWARD_DEL:
      return GameKeyAction.ERASE;
    default:
      return GameKeyAction.NONE;
  }
}

export function mapDigitKey(keyCode: number): number {
  if (keyCode >= KEYCODE_1 && keyCode <= KEYCODE_9) {
    return keyCode - KEYCODE_1 + 1;
  }
  return 0;
}
