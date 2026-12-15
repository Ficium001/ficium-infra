// ficium.net holding page until production serves the apex. Static, no secrets, no backend.
const HTML = `<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Ficium</title>
<meta name="description" content="Ficium: banks compete for you. Launching soon in Mauritius.">
<style>
  :root{color-scheme:light dark}
  body{margin:0;min-height:100vh;display:grid;place-items:center;background:#0d1330;color:#eef3ff;
       font:400 18px/1.5 system-ui,-apple-system,"Segoe UI",sans-serif}
  main{max-width:34rem;padding:2rem}
  h1{font-size:clamp(2.4rem,7vw,3.6rem);line-height:1.05;margin:0 0 1rem;font-weight:800;letter-spacing:-.02em}
  h1 span{background:linear-gradient(90deg,#3536DC,#356EF4,#8231EC);-webkit-background-clip:text;background-clip:text;color:transparent}
  p{margin:.5rem 0;color:#c7d2f0}
  a{color:#9db8ff}
</style></head>
<body><main>
  <h1>Ficium<br><span>Banks compete for you.</span></h1>
  <p>Post what you need. Banks bid. You choose. Borrowing, saving and investing.</p>
  <p>Launching soon in Mauritius.</p>
  <p><a href="mailto:kishan.jeebun@ficium.net">kishan.jeebun@ficium.net</a></p>
</main></body></html>`;


// /early-access: the brochure QR code points here, so the destinations can change without a reprint.
// Set these once the Tally form and Facebook page exist; an empty value shows the button as "coming soon".
const FEEDBACK_URL = "https://tally.so/r/e5BJd0";
const FACEBOOK_URL = "https://www.facebook.com/profile.php?id=61596707978428";

const LOGO = (w, h) => `<svg width="${w}" height="${h}" viewBox="85 18 182 125" aria-hidden="true"><defs><linearGradient id="lb" x1="85" y1="79" x2="266" y2="20" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#3536DC"/><stop offset=".5" stop-color="#356EF4"/><stop offset="1" stop-color="#4C90F6"/></linearGradient><linearGradient id="lp" x1="85" y1="141" x2="238" y2="91" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#3A148F"/><stop offset="1" stop-color="#8231EC"/></linearGradient></defs><path d="M121.78 31.83Q131 20 146 20H251q15 0 6.28 12.21l-12.56 17.58Q236 62 221.09 63.68L99.91 77.32Q85 79 94.22 67.17Z" fill="url(#lb)"/><path d="M108.1 103.75Q116 91 131 91h92q15 0 7.12 12.77l-13.24 21.46Q209 138 194 138.36l-94 2.28Q85 141 92.9 128.25Z" fill="url(#lp)"/></svg>`;

const I = (d, c = "currentColor", w = 24) => `<svg width="${w}" height="${w}" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${d}</svg>`;
const ARROW = I('<path d="M5 12h14M13 6l6 6-6 6"/>', "currentColor", 20);
const CHAT = I('<path d="M21 11.5a8.4 8.4 0 0 1-12.3 7.4L3 21l2-5.3A8.4 8.4 0 1 1 21 11.5Z"/>', "#4F46E5", 30);
const FB = `<svg width="30" height="30" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="11" fill="#fff"/><path d="M13.4 21.9v-7.1h2.4l.4-2.8h-2.8v-1.8c0-.8.2-1.4 1.4-1.4h1.5V6.3c-.3 0-1.1-.1-2.2-.1-2.2 0-3.6 1.3-3.6 3.8V12H8.1v2.8h2.4v7.1" fill="#1d1754"/></svg>`;

const button = (href, title, sub, icon, primary, step, nudge) => {
  const body = `<span class="num" aria-hidden="true">${step}</span>${icon}<span class="bt"><span class="bh"><span class="ttl">${title}</span>${ARROW}</span><span class="bs">${sub}</span></span>`;
  return href
    ? `<a class="btn${primary ? " primary" : ""}${nudge ? " nudge" : ""}" href="${href}" rel="noopener" target="_blank">${body}</a>`
    : `<span class="btn off${primary ? " primary" : ""}" aria-disabled="true">${body}</span>`;
};

const ROW = (icon, label) => `<div class="row">${icon}<span>${label}</span></div>`;

const earlyHtml = (thanks) => { const THANKS = thanks ? `<p class="thanks" role="status">Thank you! Your feedback helps shape Ficium.</p>` : ""; return `<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Ficium — Early access</title>
<meta name="description" content="Ficium is coming soon: a financial marketplace to help you explore, compare and choose financial products with confidence.">
<meta name="theme-color" content="#160f45">
<style>
  *{box-sizing:border-box}
  body{margin:0;background:#F3F2FC;color:#14142B;font:400 17px/1.5 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif;-webkit-font-smoothing:antialiased}
  .hero{position:relative;overflow:hidden;color:#fff;padding:28px 22px 150px;
    background:radial-gradient(60% 55% at 85% 70%,rgba(53,110,244,.55),transparent 70%),
               radial-gradient(45% 50% at 5% 85%,rgba(130,49,236,.6),transparent 70%),
               radial-gradient(70% 60% at 70% 0%,rgba(91,46,200,.55),transparent 70%),
               linear-gradient(160deg,#120c3d 0%,#1d1458 55%,#2a1a7a 100%)}
  .wave{position:absolute;left:0;right:0;bottom:-1px;width:100%;height:150px;display:block}
  .wrap{position:relative;max-width:1180px;margin:0 auto}
  header{display:flex;justify-content:space-between;align-items:center;gap:12px}
  .brand{display:flex;align-items:center;gap:12px;font-weight:800;font-size:30px;letter-spacing:-.03em}
  .pill{display:inline-flex;align-items:center;gap:8px;padding:8px 16px;border:1.5px solid rgba(255,255,255,.55);border-radius:999px;font-weight:600;font-size:15px;white-space:nowrap}
  .grid{display:grid;gap:40px;margin-top:48px;align-items:center}
  .tag{font-size:13px;font-weight:700;letter-spacing:.28em;background:linear-gradient(90deg,#9db8ff,#c79bff);-webkit-background-clip:text;background-clip:text;color:transparent}
  h1{margin:14px 0 16px;font-size:clamp(44px,11vw,76px);line-height:1;font-weight:800;letter-spacing:-.04em}
  h1 span{background:linear-gradient(90deg,#4ab3ff,#6f7dff 45%,#c64bff);-webkit-background-clip:text;background-clip:text;color:transparent}
  .thanks{margin:0 0 18px;padding:12px 16px;border-radius:14px;background:rgba(74,222,128,.16);border:1px solid rgba(134,239,172,.6);color:#DCFCE7;font-weight:600;max-width:640px}
  .lead{margin:0;font-size:clamp(17px,2.2vw,24px);line-height:1.45;color:#E4E2FF;max-width:640px}
  .cta{margin-top:28px;display:flex;align-items:flex-start;gap:10px;font-weight:700;font-size:17px;color:#fff}
  .cta::before{content:"";width:10px;height:10px;border-radius:50%;background:#4ade80;box-shadow:0 0 0 4px rgba(74,222,128,.25);flex:none;margin-top:7px}
  .btns{display:flex;flex-direction:column;gap:14px;margin-top:14px}
  @media (max-width:520px){.btn{gap:14px;padding:14px 16px}.btn>svg{display:none}.bt{flex:1;min-width:0}.bh{font-size:18px;gap:8px}.bs{font-size:13px}}
  .num{flex:none;width:28px;height:28px;border-radius:50%;display:flex;align-items:center;justify-content:center;font-weight:800;font-size:14px;background:#3536DC;color:#fff}
  .btn:not(.primary) .num{background:#fff;color:#1d1754}
  .nudge{animation:nudge 2s ease-in-out 3}
  @keyframes nudge{0%,100%{box-shadow:0 0 0 0 rgba(199,155,255,.0)}50%{box-shadow:0 0 0 8px rgba(199,155,255,.45)}}
  @media (prefers-reduced-motion:reduce){.nudge{animation:none;box-shadow:0 0 0 4px rgba(199,155,255,.45)}}
  .btn{display:flex;align-items:center;gap:16px;padding:16px 22px;border-radius:20px;text-decoration:none;color:#fff;border:1.5px solid rgba(255,255,255,.75);min-height:72px;transition:transform .15s}
  .btn.primary{background:#fff;color:#14142B;border-color:#fff}
  .btn:hover{transform:translateY(-2px)}
  .btn:focus-visible{outline:3px solid #c79bff;outline-offset:3px}
  .btn.off{opacity:.6}
  .bt{display:flex;flex-direction:column}
  .bh{display:flex;align-items:center;gap:10px;font-weight:700;font-size:20px;letter-spacing:-.01em}
  .ttl{white-space:nowrap}
  .bh svg{flex:none}
  .bs{font-size:14px;opacity:.85}
  .phone{justify-self:center;width:250px;height:470px;border-radius:44px;padding:12px;transform:rotate(10deg);
    background:linear-gradient(145deg,#3b3f8f,#14123a);box-shadow:0 30px 60px rgba(8,4,40,.55),inset 0 0 0 2px rgba(255,255,255,.18)}
  .screen{position:relative;height:100%;border-radius:34px;background:linear-gradient(180deg,#eef0ff,#e3e6fb);padding:52px 16px 16px;display:flex;flex-direction:column;gap:12px;color:#1d1754}
  .notch{position:absolute;top:10px;left:50%;transform:translateX(-50%);width:90px;height:22px;border-radius:12px;background:#14123a}
  .pbrand{display:flex;align-items:center;justify-content:center;gap:8px;font-weight:800;font-size:24px;letter-spacing:-.03em;margin-bottom:8px}
  .row{display:flex;align-items:center;gap:12px;background:#fff;border-radius:14px;padding:14px 12px;font-size:14px;font-weight:600;box-shadow:0 4px 12px rgba(53,54,220,.08)}
  .feats{max-width:1180px;margin:-40px auto 0;padding:0 22px 64px;display:grid;gap:36px;position:relative}
  .feat{text-align:center}
  .feat h2{margin:10px 0 6px;font-size:26px;font-weight:800;letter-spacing:-.02em;color:#120c3d}
  .feat p{margin:0;font-size:17px;color:#3A3A52}
  footer{text-align:center;font-size:14px;color:#55556E;padding:0 22px 36px}
  footer a{color:#3536DC}
  @media (min-width:880px){
    .hero{padding:40px 64px 190px}
    .wave{height:190px}
    .grid{grid-template-columns:1.9fr 1fr;margin-top:64px}
    .btns{flex-direction:row}
    .btn{flex:1}
    .phone{width:290px;height:540px;transform:rotate(14deg)}
    .feats{grid-template-columns:repeat(3,minmax(0,1fr));gap:0;margin-top:-30px}
    .feat+.feat{border-left:1px solid #D9D7EE}
  }
</style></head>
<body>
<section class="hero"><div class="wrap">
  <header>
    <div class="brand">${LOGO(56, 38)}<span>Ficium</span></div>
    <span class="pill">${I('<path d="M5 15c-1.5 1.5-2 5-2 5s3.5-.5 5-2"/><path d="M9 15l-3-3c2-6 7-9 14-9 0 7-3 12-9 14l-2-2Z"/><circle cx="15" cy="9" r="1.5"/>', "#fff", 18)}Early Access</span>
  </header>
  <div class="grid">
    <div>
      <div class="tag">MORE VALUE. LESS FRICTION.</div>
      <h1>We’re coming <span>soon!</span></h1>
      ${THANKS}<p class="lead">A financial marketplace to help you explore, compare and choose financial products with confidence.</p>
      <div class="cta">${thanks ? "One more step: follow us on Facebook to hear when we launch." : "Get involved in 2 quick steps. It takes about a minute."}</div>
      <div class="btns">
        ${button(FEEDBACK_URL, "Share your feedback", "Step 1 · Tell us what you need", CHAT, true, 1, !thanks)}
        ${button(FACEBOOK_URL, "Follow our journey", "Step 2 · Get launch updates on Facebook", FB, false, 2, thanks)}
      </div>
    </div>
    <div class="phone" aria-hidden="true"><div class="screen"><div class="notch"></div>
      <div class="pbrand">${LOGO(34, 23)}<span>Ficium</span></div>
      ${ROW(I('<rect x="3" y="6" width="18" height="14" rx="3"/><path d="M16 13h2M6 6l10-3 1 3"/>', "#8231EC"), "Borrowing / Loans")}
      ${ROW(I('<path d="M19 9c1.5 0 2 1 2 2v2h-2l-1 3h-2v2h-3v-2H9v2H6v-2.5A6 6 0 0 1 10 5h4a6 6 0 0 1 5 4Z"/><circle cx="15" cy="10" r=".8"/>', "#356EF4"), "Savings / Deposits")}
      ${ROW(I('<path d="M5 20v-5M10 20v-8M15 20v-11M20 20V5"/>', "#16A34A"), "Investments")}
      ${ROW(I('<rect x="3" y="7" width="18" height="13" rx="2"/><path d="M9 7V5h6v2M3 13h18"/>', "#3536DC"), "Business financing")}
    </div></div>
  </div>
</div>
<svg class="wave" viewBox="0 0 1440 190" preserveAspectRatio="none" aria-hidden="true"><defs><linearGradient id="wv" x1="0" x2="1"><stop offset="0" stop-color="#b57bff" stop-opacity=".55"/><stop offset=".6" stop-color="#7b8dff" stop-opacity=".35"/><stop offset="1" stop-color="#6fd0ff" stop-opacity=".5"/></linearGradient></defs><path d="M0 60C260 150 520 40 760 70s460 70 680-40v160H0Z" fill="url(#wv)"/><path d="M0 120C300 70 560 60 820 90s440 30 620-30v130H0Z" fill="#F3F2FC"/></svg>
</section>
<section class="feats">
  <div class="feat">${I('<circle cx="11" cy="11" r="7"/><path d="m20 20-4-4"/>', "#4F46E5", 48)}<h2>Explore</h2><p>Discover financial options in one place</p></div>
  <div class="feat">${I('<path d="M12 3v18M7 21h10M5 7h14M5 7l-3 6a3 3 0 0 0 6 0Zm14 0-3 6a3 3 0 0 0 6 0Z"/>', "#4F46E5", 48)}<h2>Compare</h2><p>See key details side by side</p></div>
  <div class="feat">${I('<path d="M13 2 4 14h7l-1 8 9-12h-7Z"/>', "#4F46E5", 48)}<h2>Choose</h2><p>Find what works for you, with less friction</p></div>
</section>
<footer>Questions? <a href="mailto:info@ficium.net">info@ficium.net</a> · Ficium Ltd, Mauritius</footer>
</body></html>`; };

const HEADERS = {
  "content-type": "text/html; charset=utf-8",
  "cache-control": "public, max-age=300",
  "content-security-policy": "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
  "x-content-type-options": "nosniff",
  "referrer-policy": "no-referrer",
  "permissions-policy": "camera=(), microphone=(), geolocation=()",
};

export default {
  async fetch(request) {
    const url = new URL(request.url);
    if (url.hostname.startsWith("www.")) {
      url.hostname = url.hostname.slice(4);
      return Response.redirect(url.toString(), 301);
    }
    if (url.pathname === "/robots.txt") return new Response("User-agent: *\nAllow: /\n", { headers: { "content-type": "text/plain" } });
    if (request.method !== "GET" && request.method !== "HEAD") return new Response(null, { status: 405, headers: { allow: "GET, HEAD" } });
    const path = url.pathname.replace(/\/+$/, "") || "/";
    if (path === "/earlyaccess") { url.pathname = "/early-access"; return Response.redirect(url.toString(), 301); }
    if (path === "/early-access") {
      const thanks = url.searchParams.get("thanks") === "1";
      return new Response(request.method === "HEAD" ? null : earlyHtml(thanks), { status: 200, headers: HEADERS });
    }
    return new Response(request.method === "HEAD" ? null : HTML, { status: url.pathname === "/" ? 200 : 404, headers: HEADERS });
  },
};
