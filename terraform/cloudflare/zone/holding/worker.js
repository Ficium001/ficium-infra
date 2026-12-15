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

const LOGO = `<svg width="62" height="31" viewBox="0 0 310 153" role="img" aria-label="Ficium logo"><defs><linearGradient id="b" x1="85" y1="79" x2="266" y2="20" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#3536DC"/><stop offset=".5" stop-color="#356EF4"/><stop offset="1" stop-color="#4C90F6"/></linearGradient><linearGradient id="p" x1="85" y1="141" x2="238" y2="91" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#3A148F"/><stop offset="1" stop-color="#8231EC"/></linearGradient></defs><path d="M121.78 31.83Q131 20 146 20H251q15 0 6.28 12.21l-12.56 17.58Q236 62 221.09 63.68L99.91 77.32Q85 79 94.22 67.17Z" fill="url(#b)"/><path d="M108.1 103.75Q116 91 131 91h92q15 0 7.12 12.77l-13.24 21.46Q209 138 194 138.36l-94 2.28Q85 141 92.9 128.25Z" fill="url(#p)"/></svg>`;

const button = (href, label, primary) => href
  ? `<a class="btn${primary ? " primary" : ""}" href="${href}" rel="noopener" target="_blank">${label}</a>`
  : `<span class="btn off" aria-disabled="true">${label} · coming soon</span>`;

const EARLY_HTML = `<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Ficium — Early access</title>
<meta name="description" content="Ficium is coming soon. Help us build a financial marketplace that puts your choices first.">
<style>
  body{margin:0;min-height:100vh;background:linear-gradient(165deg,#E6E9FF,#EEEBFF 55%,#F3E8FE);color:#14142B;
       font:400 17px/1.55 system-ui,-apple-system,"Segoe UI",sans-serif}
  .bar{height:8px;background:linear-gradient(90deg,#3536DC,#356EF4,#8231EC)}
  main{max-width:30rem;margin:0 auto;padding:2.5rem 1.5rem 3rem;display:flex;flex-direction:column;gap:1.25rem}
  .brand{display:flex;align-items:center;gap:.6rem;font-weight:700;font-size:1.6rem;letter-spacing:-.02em}
  .tag{font-size:.8rem;font-weight:600;letter-spacing:.08em;color:#3536DC;text-transform:uppercase;margin-top:.5rem}
  h1{font-size:clamp(2.2rem,9vw,3rem);line-height:1.05;margin:0;font-weight:800;letter-spacing:-.03em}
  h1 span{color:#8231EC}
  p{margin:0;color:#3A3A52}
  .chips{display:flex;gap:.5rem;flex-wrap:wrap}
  .chip{padding:.35rem .85rem;border-radius:999px;color:#fff;font-size:.85rem;font-weight:600}
  .btns{display:flex;flex-direction:column;gap:.75rem;margin-top:.5rem}
  .btn{display:block;text-align:center;padding:1rem;border-radius:14px;font-weight:600;text-decoration:none;
       background:#fff;color:#14142B;border:1.5px solid #3536DC;min-height:1.5rem}
  .btn.primary{background:#3536DC;color:#fff}
  .btn.off{border-color:#C9C9DD;color:#55556E}
  .btn:focus-visible{outline:3px solid #8231EC;outline-offset:2px}
  footer{font-size:.85rem;color:#55556E;margin-top:1rem}
  footer a{color:#3536DC}
</style></head>
<body><div class="bar"></div><main>
  <div class="brand">${LOGO}<span>Ficium</span></div>
  <div class="tag">More value. Less friction.</div>
  <h1>We're coming <span>soon!</span></h1>
  <p>Help us build a financial marketplace that puts your choices first. Tell us what you need, and banks compete for your business.</p>
  <div class="chips"><span class="chip" style="background:#3536DC">Borrow</span><span class="chip" style="background:#1F5FE0">Save</span><span class="chip" style="background:#8231EC">Invest</span></div>
  <div class="btns">
    ${button(FEEDBACK_URL, "Share your feedback", true)}
    ${button(FACEBOOK_URL, "Follow our journey", false)}
  </div>
  <footer>Questions? <a href="mailto:info@ficium.net">info@ficium.net</a> · Ficium Ltd, Mauritius</footer>
</main></body></html>`;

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
    if (path === "/early-access") return new Response(request.method === "HEAD" ? null : EARLY_HTML, { status: 200, headers: HEADERS });
    return new Response(request.method === "HEAD" ? null : HTML, { status: url.pathname === "/" ? 200 : 404, headers: HEADERS });
  },
};
