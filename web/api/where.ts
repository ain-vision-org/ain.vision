// «أنا فين؟» (W09): الإحداثيات ← اسم الشارع والمنطقة بالعربي من OpenStreetMap (Nominatim، مجاني).
// الإحداثيات مابتتحفظش ومابتتكتبش في أي سجل. بتتبعت بس بعد ما المستخدم يسأل.
// Nominatim شرطه: اسم واضح للتطبيق، وطلب واحد في الثانية بالكتير، وذكر OpenStreetMap (في الإعدادات).

export const USER_AGENT = 'ain-vision/1.0 (https://ain-vision.vercel.app)';
export const TIMEOUT_MS = 8000;

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });
}

interface Address {
  house_number?: string;
  road?: string;
  pedestrian?: string;
  neighbourhood?: string;
  quarter?: string;
  suburb?: string;
  city_district?: string;
  city?: string;
  town?: string;
  village?: string;
  state?: string;
}

/** أهم 3 أجزاء: الشارع، والحي، والمدينة. من غير تكرار. */
export function describePlace(a: Address, separator = '، '): string {
  const parts = [
    a.road ?? a.pedestrian,
    a.neighbourhood ?? a.quarter ?? a.suburb ?? a.city_district,
    a.city ?? a.town ?? a.village ?? a.state,
  ].filter((p): p is string => !!p && p.trim().length > 0);
  return [...new Set(parts)].join(separator);
}

export async function handle(req: Request, fetcher: typeof fetch = fetch): Promise<Response> {
  if (req.method !== 'POST') return json({ error: 'method' }, 405);
  const origin = req.headers.get('origin');
  const host = req.headers.get('x-forwarded-host') ?? req.headers.get('host');
  if (!origin || !host || new URL(origin).host !== host) return json({ error: 'forbidden' }, 403);
  let lat: number, lon: number;
  try {
    const b = (await req.json()) as { lat?: unknown; lon?: unknown };
    lat = Number(b.lat);
    lon = Number(b.lon);
  } catch {
    return json({ error: 'bad_request' }, 400);
  }
  if (!Number.isFinite(lat) || !Number.isFinite(lon) || Math.abs(lat) > 90 || Math.abs(lon) > 180) return json({ error: 'bad_request' }, 400);

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), TIMEOUT_MS);
  try {
    const url = `https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=${lat.toFixed(6)}&lon=${lon.toFixed(6)}&zoom=18&addressdetails=1&accept-language=ar`;
    const r = await fetcher(url, { signal: controller.signal, headers: { 'user-agent': USER_AGENT, accept: 'application/json' } });
    if (r.status === 429) return json({ error: 'busy' }, 429);
    if (!r.ok) return json({ error: 'upstream' }, 502);
    const data = (await r.json()) as { address?: Address };
    const place = data.address ? describePlace(data.address) : '';
    return json({ place });
  } catch {
    return json({ error: controller.signal.aborted ? 'timeout' : 'upstream' }, 504);
  } finally {
    clearTimeout(timer);
  }
}

export function POST(req: Request): Promise<Response> {
  return handle(req);
}
