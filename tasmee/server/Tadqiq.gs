/* تدقيق المحفوظ — يحفظ تدقيقات المعلم الأسبوعية في خصائص هذا المشروع.
   التطبيق: https://barahimahmad754-gif.github.io/Wallet/tadqiq/
   كل استدعاء يتحقق من رمز المعلم نفسه (checkPin) قبل القراءة أو الكتابة.

   ما يُحفظ:
   tq.s.<id>  تدقيق واحد: {sid: اسم الطالب, date, from, to (السورة من صفر), hes, err, q (جودة القراءة ٠–٢), note, at}
   tq.hifz    «وين واصل» إذا حدده المعلم يدويًا: {"اسم الطالب": {s: رقم السورة من صفر}, ...}
   tq.weeks   طالبا كل أسبوع: {"2026-12-20": ["اسم","اسم"], ...} */

function tqAuth_(pin) {
  var r = checkPin(String(pin || ""));
  if (!r || !r.ok) throw new Error(r && r.locked ? "pin locked" : "pin");
}

function tqGet(pin) {
  tqAuth_(pin);
  var all = PropertiesService.getScriptProperties().getProperties(), d = { hifz: {}, weeks: {}, sessions: {} };
  Object.keys(all).forEach(function (k) {
    if (k.indexOf("tq.") !== 0) return;
    var v; try { v = JSON.parse(all[k]) } catch (e) { return }
    if (k === "tq.hifz") d.hifz = v;
    else if (k === "tq.weeks") d.weeks = v;
    else if (k.indexOf("tq.s.") === 0) d.sessions[k.slice(5)] = v;
  });
  return d;
}

/* ops: [{k:"s"|"h"|"w", id, v}] — v = null يحذف */
function tqSave(pin, ops) {
  tqAuth_(pin);
  var lock = LockService.getScriptLock(); lock.waitLock(20000);
  try {
    var P = PropertiesService.getScriptProperties(), maps = {};
    function map_(key) { if (!maps[key]) { try { maps[key] = JSON.parse(P.getProperty(key) || "{}") } catch (e) { maps[key] = {} } } return maps[key] }
    (Array.isArray(ops) ? ops : []).forEach(function (o) {
      if (!o) return;
      if (o.k === "s") {
        var id = String(o.id || "").replace(/[^\w\-]/g, "").slice(0, 40); if (!id) return;
        if (o.v) P.setProperty("tq.s." + id, JSON.stringify(o.v)); else P.deleteProperty("tq.s." + id);
      } else if (o.k === "h" || o.k === "w") {
        var m = map_(o.k === "h" ? "tq.hifz" : "tq.weeks"), key = String(o.id || "").slice(0, 100); if (!key) return;
        if (o.v === null || o.v === undefined) delete m[key]; else m[key] = o.v;
      }
    });
    /* الأسابيع الأقدم من ٢٠٠ يوم لا حاجة لها */
    if (maps["tq.weeks"]) {
      var old = Utilities.formatDate(new Date(Date.now() - 200 * 864e5), Session.getScriptTimeZone(), "yyyy-MM-dd");
      Object.keys(maps["tq.weeks"]).forEach(function (w) { if (w < old) delete maps["tq.weeks"][w] });
    }
    Object.keys(maps).forEach(function (k) { P.setProperty(k, JSON.stringify(maps[k])) });
  } finally { lock.releaseLock() }
  return { ok: true };
}
