"""A deliberately weak app on 127.0.0.1, for selftest.sh only. Logs the Access header of each call."""
import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

SPEC = {"openapi": "3.0.0", "info": {"title": "weak", "version": "1"}, "paths": {"/v1/echo": {"get": {
    "parameters": [{"name": "q", "in": "query", "schema": {"type": "string"}, "example": "a"}],
    "responses": {"200": {"description": "ok"}}}}}}


class Weak(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def do_GET(self):
        u = urlparse(self.path)
        with open(sys.argv[2], "a") as f:
            f.write(f"{u.path} {self.headers.get('CF-Access-Client-Id')}\n")
        spec = u.path == "/v1/openapi.json"
        page = json.dumps(SPEC) if spec else f'<a href="/p2">x</a>{parse_qs(u.query).get("q", [""])[0]}'
        self.send_response(200)
        self.send_header("Content-Type", "application/json" if spec else "text/html")
        self.end_headers()
        self.wfile.write(page.encode())


ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), Weak).serve_forever()
