import { start } from './app';
import './style.css';

const app = document.getElementById('app');
if (app) start(app);

// بيخزّن الموقع والموديل على الموبايل بعد أول فتحة، عشان الفلوس تشتغل من غير نت.
if ('serviceWorker' in navigator && import.meta.env.PROD) {
  navigator.serviceWorker.register('/sw.js').catch(() => undefined);
}
