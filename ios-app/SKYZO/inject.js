// רץ רק בתוך אפליקציית האייפון, לפני שהאתר נטען. האתר עצמו לא משתנה.
(function () {
  if (location.hostname !== 'skyzo.co.il') return;
  var KEY = 'flightcheck.shoots.v1';
  function post(m) { try { webkit.messageHandlers.skyzo.postMessage(m); } catch (e) {} }

  // האתר יודע שהוא רץ כאפליקציה, ולא מציע "הוספה למסך הבית"
  try { Object.defineProperty(navigator, 'standalone', { value: true, configurable: true }); } catch (e) {}

  // כניסה רק עם קוד במייל
  function style() {
    var s = document.createElement('style');
    s.textContent = '.pv.g,.pv.ms,.or.or-big{display:none!important}';
    (document.head || document.documentElement).appendChild(s);
  }
  if (document.documentElement) style(); else document.addEventListener('DOMContentLoaded', style);

  // ימי צילום עתידיים, בשביל התזכורות. רק מה שצריך, בלי הערות ובלי לקוחות
  var timer, last;
  function send() {
    var list = [], lang = 'he';
    try { list = JSON.parse(localStorage.getItem(KEY) || '[]'); lang = localStorage.getItem('flightcheck.lang') || 'he'; } catch (e) {}
    if (!Array.isArray(list)) list = [];
    var out = list.filter(function (x) { return x && x.id && x.date && !x.done && !/cancel/.test(x.status || ''); })
      .map(function (x) { return { id: String(x.id), name: String(x.name || ''), place: String(x.place || ''), date: String(x.date) }; });
    var key = lang + JSON.stringify(out);
    if (key === last) return;
    last = key;
    post({ type: 'shoots', lang: lang, shoots: out });
  }
  function later() { clearTimeout(timer); timer = setTimeout(send, 800); }
  ['setItem', 'removeItem', 'clear'].forEach(function (fn) {
    var orig = Storage.prototype[fn];
    Storage.prototype[fn] = function (k) {
      var r = orig.apply(this, arguments);
      if (this === window.localStorage && (fn === 'clear' || k === KEY || k === 'flightcheck.lang')) later();
      return r;
    };
  });
  later();

  // קובץ יומן: הורדה לא עובדת בתוך אפליקציה, לכן פותחים את חלון השיתוף של האייפון
  var blobs = {}, make = URL.createObjectURL, click = HTMLAnchorElement.prototype.click;
  URL.createObjectURL = function (b) {
    var u = make.apply(URL, arguments);
    if (b && /^text\/calendar/.test(b.type || '')) blobs[u] = b;
    return u;
  };
  HTMLAnchorElement.prototype.click = function () {
    var b = this.hasAttribute('download') && blobs[this.href];
    if (!b) return click.apply(this, arguments);
    delete blobs[this.href];
    b.text().then(function (t) { post({ type: 'ics', text: t }); });
  };
})();
