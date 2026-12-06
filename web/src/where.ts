// «أنا فين؟» في المتصفح: الـ GPS بعد ما المستخدم يسأل بس، وبعدين اسم المكان من /api/where.
import config from './config.json';

export type WhereResult =
  | { ok: true; place: string; rough: boolean }
  | { ok: false; reason: 'denied' | 'unavailable' | 'offline' | 'failed' };

function position(): Promise<GeolocationPosition> {
  return new Promise((resolve, reject) =>
    navigator.geolocation.getCurrentPosition(resolve, reject, {
      enableHighAccuracy: true,
      timeout: config.gps_timeout_ms,
      maximumAge: config.gps_max_age_ms,
    }),
  );
}

export async function whereAmI(fetcher: typeof fetch = fetch): Promise<WhereResult> {
  if (!('geolocation' in navigator)) return { ok: false, reason: 'unavailable' };
  let pos: GeolocationPosition;
  try {
    pos = await position();
  } catch (e) {
    return { ok: false, reason: (e as GeolocationPositionError)?.code === 1 ? 'denied' : 'unavailable' };
  }
  if (navigator.onLine === false) return { ok: false, reason: 'offline' };
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), config.where_timeout_ms);
  try {
    const r = await fetcher('/api/where', {
      method: 'POST',
      signal: controller.signal,
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ lat: pos.coords.latitude, lon: pos.coords.longitude }),
    });
    if (!r.ok) return { ok: false, reason: 'failed' };
    const { place } = (await r.json()) as { place?: string };
    if (!place) return { ok: false, reason: 'failed' };
    return { ok: true, place, rough: pos.coords.accuracy > config.gps_rough_meters };
  } catch {
    return { ok: false, reason: (navigator as Navigator).onLine ? 'failed' : 'offline' };
  } finally {
    clearTimeout(timer);
  }
}
