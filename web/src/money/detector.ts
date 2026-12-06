// موديل الفلوس جوه المتصفح (money.onnx = نفس money.tflite متحوّل، نفس النتايج).
// شغال على الموبايل نفسه من غير نت بعد أول فتحة. لقطة واحدة في كل مرة.
import * as ort from 'onnxruntime-web/wasm';
import { decodeYolo, letterbox, modelBoxToFrame, rgbaToInput } from './decode';
import type { Detection } from './logic';
import type { MoneySettings } from './settings';

export class MoneyDetector {
  private session: ort.InferenceSession | null = null;
  private canvas: HTMLCanvasElement | OffscreenCanvas | null = null;
  private busy = false;

  constructor(private s: MoneySettings, private modelUrl = '/model/money.onnx') {}

  get loaded() { return this.session !== null; }

  async load(): Promise<boolean> {
    try {
      ort.env.wasm.wasmPaths = '/ort/';
      ort.env.wasm.numThreads = 1; // من غير cross-origin isolation مفيش threads.
      this.session = await ort.InferenceSession.create(this.modelUrl, { executionProviders: ['wasm'] });
      return true;
    } catch {
      this.session = null;
      return false;
    }
  }

  /** null لو فيه لقطة لسه شغالة. */
  async detect(source: CanvasImageSource, width: number, height: number): Promise<Detection[] | null> {
    const session = this.session;
    if (!session || this.busy || width === 0 || height === 0) return null;
    this.busy = true;
    try {
      const size = this.s.inputSize;
      const lb = letterbox(width, height, size);
      const ctx = this.context(size);
      ctx.fillStyle = 'rgb(114,114,114)';
      ctx.fillRect(0, 0, size, size);
      ctx.drawImage(source, 0, 0, width, height, lb.padX, lb.padY, lb.newW, lb.newH);
      const rgba = ctx.getImageData(0, 0, size, size).data;
      const input = new ort.Tensor('float32', rgbaToInput(rgba, size), [1, 3, size, size]);
      const result = await session.run({ [session.inputNames[0]]: input });
      const out = result[session.outputNames[0]].data as Float32Array;
      return decodeYolo(out, this.s.classes.length, this.s.noise, this.s.nmsIou).map((d) => ({
        ...d,
        box: modelBoxToFrame(d.box, lb, size),
      }));
    } finally {
      this.busy = false;
    }
  }

  private context(size: number) {
    if (!this.canvas) {
      this.canvas = typeof OffscreenCanvas !== 'undefined' ? new OffscreenCanvas(size, size) : document.createElement('canvas');
      this.canvas.width = size;
      this.canvas.height = size;
    }
    return this.canvas.getContext('2d', { willReadFrequently: true }) as CanvasRenderingContext2D;
  }
}
