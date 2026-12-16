// SKYZO: מספרי ביקורים כלליים מ־Cloudflare Web Analytics, בשביל הווידג'ט בטלפון.
// המפתח (CF_API_TOKEN) נשמר רק בהגדרות של Cloudflare Pages, אף פעם לא בקוד.
// מוחזרים רק סכומים: בלי כתובות IP, בלי מזהים ובלי שום פרט על אדם.
const ACCOUNT = '9c43ecd2f0c92c81baa1cab9e1682cbe';
const SITE_TAG = 'a6fb8abc21cc4a0e9dcc4224fe26d16a';
const TZ = 'Asia/Jerusalem';

function dayOf(iso) { // תאריך לפי שעון ישראל
  return new Intl.DateTimeFormat('en-CA', { timeZone: TZ, year: 'numeric', month: '2-digit', day: '2-digit' }).format(new Date(iso));
}
function json(obj, status, maxAge) {
  return new Response(JSON.stringify(obj), { status, headers: {
    'content-type': 'application/json; charset=utf-8',
    'cache-control': 'public, max-age=' + maxAge,
    'access-control-allow-origin': '*',
    'x-robots-tag': 'noindex' } });
}

export async function onRequestGet(context) {
  const token = context.env.CF_API_TOKEN || context.env.CF_API_TOKEN1;
  if (!token) return json({ error: 'not configured' }, 503, 60);

  const cache = caches.default;
  const key = new Request(new URL('/stats?v=1', context.request.url).toString());
  const hit = await cache.match(key);
  if (hit) return hit;

  const now = new Date();
  const from = new Date(now.getTime() - 8 * 86400e3);
  const query = `query($a:String!,$f:Time!,$t:Time!,$tag:String!){viewer{accounts(filter:{accountTag:$a}){
    hours:rumPageloadEventsAdaptiveGroups(limit:500,filter:{datetime_geq:$f,datetime_leq:$t,siteTag:$tag},orderBy:[datetimeHour_ASC]){sum{visits} dimensions{datetimeHour}}
    dev:rumPageloadEventsAdaptiveGroups(limit:5,filter:{datetime_geq:$f,datetime_leq:$t,siteTag:$tag},orderBy:[sum_visits_DESC]){sum{visits} dimensions{deviceType}}
    ref:rumPageloadEventsAdaptiveGroups(limit:15,filter:{datetime_geq:$f,datetime_leq:$t,siteTag:$tag},orderBy:[sum_visits_DESC]){sum{visits} dimensions{refererHost}}
    cty:rumPageloadEventsAdaptiveGroups(limit:5,filter:{datetime_geq:$f,datetime_leq:$t,siteTag:$tag},orderBy:[sum_visits_DESC]){sum{visits} dimensions{countryName}}
  }}}`;
  let r;
  try {
    r = await fetch('https://api.cloudflare.com/client/v4/graphql', {
      method: 'POST',
      headers: { 'content-type': 'application/json', authorization: 'Bearer ' + token },
      body: JSON.stringify({ query, variables: { a: ACCOUNT, f: from.toISOString(), t: now.toISOString(), tag: SITE_TAG } }) });
  } catch (e) { return json({ error: 'fetch failed' }, 500, 30); }
  const j = await r.json().catch(() => null);
  const acc = j && j.data && j.data.viewer && j.data.viewer.accounts && j.data.viewer.accounts[0];
  if (!r.ok || !acc) return json({ error: 'upstream', status: r.status, detail: ((j && j.errors) || []).map(e => e.message).join('; ').slice(0, 300) }, 500, 30);

  // ימים לפי שעון ישראל, 7 הימים האחרונים כולל היום
  const byDay = {};
  for (const h of acc.hours) { const d = dayOf(h.dimensions.datetimeHour); byDay[d] = (byDay[d] || 0) + h.sum.visits; }
  const days = [];
  for (let i = 6; i >= 0; i--) { const d = dayOf(new Date(now.getTime() - i * 86400e3).toISOString()); days.push({ d, v: byDay[d] || 0 }); }
  const today = days[6].v, yesterday = days[5].v, week = days.reduce((s, x) => s + x.v, 0);

  const devices = { mobile: 0, desktop: 0, tablet: 0 };
  for (const x of acc.dev) { const k = x.dimensions.deviceType; if (k in devices) devices[k] += x.sum.visits; }

  // מקורות: מאחדים את כל הכתובות של פייסבוק וגוגל, וכניסה בלי מקור (וואטסאפ, אינסטגרם, הקלדה) היא "direct"
  const src = {};
  for (const x of acc.ref) {
    const h = (x.dimensions.refererHost || '').toLowerCase();
    const k = !h || h.endsWith('skyzo.co.il') ? 'direct' : /facebook|fb\./.test(h) ? 'facebook' : /instagram/.test(h) ? 'instagram' : /google/.test(h) ? 'google' : /bing/.test(h) ? 'bing' : /chatgpt|openai/.test(h) ? 'chatgpt' : h;
    if (/^(localhost|127\.|192\.168\.)/.test(h)) continue; // בדיקות מקומיות לא נספרות כמקור
    src[k] = (src[k] || 0) + x.sum.visits;
  }
  const sources = Object.entries(src).sort((a, b) => b[1] - a[1]).slice(0, 5).map(([name, v]) => ({ name, v }));
  const countries = acc.cty.map(x => ({ c: x.dimensions.countryName, v: x.sum.visits }));

  const res = json({ site: 'skyzo.co.il', updated: now.toISOString(), today, yesterday, week, days, devices, sources, countries }, 200, 300);
  context.waitUntil(cache.put(key, res.clone()));
  return res;
}
