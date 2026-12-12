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
    return new Response(request.method === "HEAD" ? null : HTML, { status: url.pathname === "/" ? 200 : 404, headers: HEADERS });
  },
};
