const HIJRI_MONTHS = ['محرم','صفر','ربيع الأول','ربيع الآخر','جمادى الأولى','جمادى الآخرة','رجب','شعبان','رمضان','شوال','ذو القعدة','ذو الحجة'];

// تاريخ اليوم الهجري (أم القرى)
function hijriOf(date) {
  const parts = new Intl.DateTimeFormat('en-u-ca-islamic-umalqura', { year: 'numeric', month: 'numeric' })
    .formatToParts(new Date(date));
  const get = t => parseInt(parts.find(p => p.type === t).value, 10);
  return { year: get('year'), month: get('month') };
}

// تحويل الأرقام العربية إلى إنجليزية
const toLatin = s => String(s)
  .replace(/[٠-٩]/g, d => d.charCodeAt(0) - 0x660)
  .replace(/[۰-۹]/g, d => d.charCodeAt(0) - 0x6F0);

const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

// عدد أجزاء الاسم، مع اعتبار "عبد الله" و"أبو بكر" و"آل سعود" جزءاً واحداً
const nameParts = s => s.trim().replace(/(^|\s)(عبد|أبو|ابو|آل)\s+/g, '$1$2').split(/\s+/).length;

const NUMBER_WORDS = { 'واحد': 1, 'اثنين': 2, 'ثلاث': 3, 'تلات': 3, 'اربع': 4, 'خمس': 5, 'ست': 6, 'سبع': 7, 'ثمان': 8, 'ثمن': 8, 'تسع': 9, 'عشر': 10, 'عشرين': 20 };

// يفهم ما كُتب عن آخر عمرة: عدد السنوات وقت التسجيل، أو Infinity إن لم يعتمر، أو null إن لم يتضح
function readUmrah(text, at) {
  const s = toLatin(text).replace(/[\u064B-\u0652\u0640]/g, '').replace(/[أإآ]/g, 'ا').replace(/ة/g, 'ه').replace(/ى/g, 'ي').replace(/\s+/g, ' ').trim();
  const h = hijriOf(at);
  const year = s.match(/(^|\D)(14\d\d|20\d\d)(\D|$)/);
  if (year) {
    const y = +year[2];
    return Math.max(0, (y > 1900 ? new Date(at).getFullYear() : h.year) - y);
  }

  const words = Object.keys(NUMBER_WORDS).sort((a, b) => b.length - a.length).join('|');
  const num = `(\\d{1,2}|(?:${words})ه?)`;
  const value = n => /\d/.test(n) ? +n : NUMBER_WORDS[n] || NUMBER_WORDS[n.slice(0, -1)];
  const unit = '(?:سن|عام|اعوام)';

  if (/شهر|اشهر|شهور|اسبوع|اسابيع|ايام|يوم|(هذه|هذي|ها) ?(ال)?(سنه|عام)|هذا العام|السنه هذ/.test(s)) return 0;
  if (/سنتين|سنتان|عامين|عامان/.test(s)) return 2;
  const counted = s.match(new RegExp(`${num} ?${unit}`));
  if (counted) return value(counted[1]);
  const bare = s.replace(/(^| )(قبل|من|منذ|تقريبا|حوالي|اكثر|يمكن|لي)(?= |$)/g, ' ').trim();
  const alone = bare.match(new RegExp(`^${num}$`));
  if (alone) return value(alone[1]);
  if (/(^| )(سنه|عام)( |$)|(السنه|العام) (الماضي|اللي|الي|الفايت)/.test(s)) return 1;
  if (/رمضان/.test(s)) return h.month > 9 ? 0 : 1;
  if (/^(لا|ابدا|كلا|لا يوجد|مافي|ما فيه)$|ولا مره|ابدا|اول مره|(^| )(ما|لم|لا|ولا) ?(قد |سبق (لي )?(ان )?)?[اتين]?ع?تمر|ما ?سبق/.test(s)) return Infinity;
  return null;
}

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
