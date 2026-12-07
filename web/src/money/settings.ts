// الإعدادات من نفس ملف التطبيق (app/assets/config/money.json): مكان واحد للحدود والتوقيتات.
import raw from '../../../app/assets/config/money.json';

export interface MoneySettings {
  high: number;
  low: number;
  noise: number;
  averageFrames: number;
  matchIou: number;
  flipMissedFrames: number;
  flipAreaRatio: number;
  goneAfter: number;
  repeatCooldown: number;
  sceneSettle: number;
  unsureHold: number;
  unsureRepeat: number;
  inputSize: number;
  nmsIou: number;
  classes: { id: string; value: number | null }[];
}

export function moneySettings(json: typeof raw = raw): MoneySettings {
  return {
    high: json.thresholds.high,
    low: json.thresholds.low,
    noise: json.thresholds.noise,
    averageFrames: json.tracking.average_frames,
    matchIou: json.tracking.match_iou,
    flipMissedFrames: json.tracking.flip_missed_frames,
    flipAreaRatio: json.tracking.flip_area_ratio,
    goneAfter: json.timing.gone_after,
    repeatCooldown: json.timing.repeat_cooldown,
    sceneSettle: json.timing.scene_settle,
    unsureHold: json.timing.unsure_hold,
    unsureRepeat: json.timing.unsure_repeat,
    inputSize: json.model.input_size,
    nmsIou: json.model.nms_iou,
    classes: json.model.classes,
  };
}
