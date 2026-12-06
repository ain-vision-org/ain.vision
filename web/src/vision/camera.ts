// الكاميرا الخلفية. بتفتح في «شوف» بس وبتقفل لما يخرج (قرار 25). مفيش صورة بتتحفظ.
export class Camera {
  readonly video: HTMLVideoElement;
  private stream: MediaStream | null = null;

  constructor() {
    this.video = document.createElement('video');
    this.video.playsInline = true;
    this.video.muted = true;
    this.video.setAttribute('aria-hidden', 'true');
  }

  get width() { return this.video.videoWidth; }
  get height() { return this.video.videoHeight; }
  get running() { return this.stream !== null; }

  /** 'denied' لو المستخدم رفض، 'unavailable' لو مفيش كاميرا. */
  async start(): Promise<'ok' | 'denied' | 'unavailable'> {
    if (!navigator.mediaDevices?.getUserMedia) return 'unavailable';
    try {
      this.stream = await navigator.mediaDevices.getUserMedia({
        audio: false,
        video: { facingMode: { ideal: 'environment' }, width: { ideal: 1280 }, height: { ideal: 720 } },
      });
      this.video.srcObject = this.stream;
      await this.video.play();
      return 'ok';
    } catch (e) {
      this.stop();
      const name = (e as DOMException)?.name;
      return name === 'NotAllowedError' || name === 'SecurityError' ? 'denied' : 'unavailable';
    }
  }

  stop() {
    this.stream?.getTracks().forEach((t) => t.stop());
    this.stream = null;
    this.video.srcObject = null;
  }

  /** لقطة واحدة في الذاكرة (لـ القراية أو Gemini). [crop] من 0 لـ 1 لو عايزين حتة بس. */
  grab(maxSide = 1280, crop?: { left: number; top: number; right: number; bottom: number }): HTMLCanvasElement | null {
    const w = this.width, h = this.height;
    if (!w || !h) return null;
    const sx = crop ? crop.left * w : 0;
    const sy = crop ? crop.top * h : 0;
    const sw = crop ? (crop.right - crop.left) * w : w;
    const sh = crop ? (crop.bottom - crop.top) * h : h;
    const scale = Math.min(1, maxSide / Math.max(sw, sh));
    const c = document.createElement('canvas');
    c.width = Math.max(1, Math.round(sw * scale));
    c.height = Math.max(1, Math.round(sh * scale));
    c.getContext('2d')!.drawImage(this.video, sx, sy, sw, sh, 0, 0, c.width, c.height);
    return c;
  }
}

/** الصورة كـ JPEG base64 (من غير "data:") عشان تتبعت. */
export function toJpegBase64(c: HTMLCanvasElement, quality = 0.8): string {
  return c.toDataURL('image/jpeg', quality).split(',')[1];
}
