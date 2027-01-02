// SKYZO: המפתח הציבורי של תצלום האוויר (Esri). שמור בהגדרות של Cloudflare Pages בשם ESRI_KEY, לא בקוד.
// הוא עובד רק מהכתובת skyzo.co.il, ויש לו הרשאה רק למפות בסיס. תקף עד 31.12.2027.
export function onRequestGet({ request, env }) {
  const site = request.headers.get('Sec-Fetch-Site');
  const ok = env.ESRI_KEY && (!site || site === 'same-origin');
  return new Response(JSON.stringify(ok ? { k: env.ESRI_KEY } : {}), {
    status: ok ? 200 : 404,
    headers: { 'Content-Type': 'application/json', 'Cache-Control': ok ? 'private, max-age=3600' : 'no-store', 'X-Robots-Tag': 'noindex' }
  });
}
