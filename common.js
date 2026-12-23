// مشترك بين صفحة التسجيل ولوحة المشرف
const UMRAH = [
  { v: "never", t: "ما اعتمرت من قبل" },
  { v: "6m", t: "خلال آخر ٦ أشهر" },
  { v: "1y", t: "من ٦ أشهر إلى سنة" },
  { v: "2y", t: "من سنة إلى سنتين" },
  { v: "5y", t: "من سنتين إلى ٥ سنوات" },
  { v: "5y+", t: "أكثر من ٥ سنوات" },
];
const umrahText = v => (UMRAH.find(u => u.v === v) || {}).t || v;

const AGES = [
  { t: "أقل من ١٨", min: 0, max: 17 },
  { t: "١٨ – ٣٠", min: 18, max: 30 },
  { t: "٣١ – ٤٥", min: 31, max: 45 },
  { t: "٤٦ – ٦٠", min: 46, max: 60 },
  { t: "فوق ٦٠", min: 61, max: 200 },
];

const esc = s => String(s ?? "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

// يحوّل الأرقام العربية إلى إنجليزية ويشيل المسافات و+966
function normPhone(p) {
  p = String(p || "").replace(/[٠-٩]/g, d => "٠١٢٣٤٥٦٧٨٩".indexOf(d)).replace(/[^\d]/g, "");
  if (p.startsWith("966")) p = "0" + p.slice(3);
  if (p.startsWith("5") && p.length === 9) p = "0" + p;
  return p;
}
const normNum = s => String(s || "").replace(/[٠-٩]/g, d => "٠١٢٣٤٥٦٧٨٩".indexOf(d));

function makeClient() {
  const c = window.APP_CONFIG || {};
  if (!c.SUPABASE_URL || !c.SUPABASE_ANON_KEY || !window.supabase) return null;
  return window.supabase.createClient(c.SUPABASE_URL, c.SUPABASE_ANON_KEY);
}
