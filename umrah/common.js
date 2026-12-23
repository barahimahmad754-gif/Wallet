const HIJRI_MONTHS = ['محرم','صفر','ربيع الأول','ربيع الآخر','جمادى الأولى','جمادى الآخرة','رجب','شعبان','رمضان','شوال','ذو القعدة','ذو الحجة'];

// تاريخ اليوم الهجري (أم القرى)
function hijriToday() {
  const parts = new Intl.DateTimeFormat('en-u-ca-islamic-umalqura', { year: 'numeric', month: 'numeric' })
    .formatToParts(new Date());
  const get = t => parseInt(parts.find(p => p.type === t).value, 10);
  return { year: get('year'), month: get('month') };
}

// تحويل الأرقام العربية إلى إنجليزية
const toLatin = s => String(s)
  .replace(/[٠-٩]/g, d => d.charCodeAt(0) - 0x660)
  .replace(/[۰-۹]/g, d => d.charCodeAt(0) - 0x6F0);

const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

async function api(body) {
  if (!window.API_URL) throw new Error('لم يتم ربط الخادم بعد');
  let out;
  try {
    // نص عادي لتجنب فحص CORS المسبق في Apps Script
    const res = await fetch(window.API_URL, { method: 'POST', headers: { 'Content-Type': 'text/plain;charset=utf-8' }, body: JSON.stringify(body) });
    out = await res.json();
  } catch (e) {
    throw new Error('تعذر الاتصال، تأكد من الإنترنت وحاول مرة أخرى');
  }
  if (!out.ok) throw new Error(out.error || 'حدث خطأ');
  return out;
}
