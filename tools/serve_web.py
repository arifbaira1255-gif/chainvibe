#!/usr/bin/env python3
"""
Static server with SPA fallback.

A Flutter web build is a single-page app: `/feed`, `/explore`, `/spark/abc` are
all routes the client router handles, and none of them exist as files on disk.
A plain `python -m http.server` answers those with 404, which is exactly what
breaks a shared deep link in production.

This server serves the real file when one exists and falls back to index.html
otherwise, so every route boots the app and the router takes over.

    python3 tools/serve_web.py build/web 8095
"""

import os
import sys
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer


class SpaHandler(SimpleHTTPRequestHandler):
    def do_GET(self):
        path = self.translate_path(self.path)

        # A real file (or directory with an index) wins.
        if os.path.isfile(path):
            return super().do_GET()
        if os.path.isdir(path) and os.path.isfile(os.path.join(path, "index.html")):
            return super().do_GET()

        # Anything else is a client route: hand back the app shell.
        self.path = "/index.html"
        return super().do_GET()

    def end_headers(self):
        # The build is content-hashed, but index.html must never be cached or a
        # deploy will keep serving the old shell.
        if self.path.endswith("index.html") or self.path == "/":
            self.send_header("Cache-Control", "no-cache, no-store, must-revalidate")
        super().end_headers()

    def log_message(self, fmt, *args):
        # Quieter than the default; one line per request is enough.
        sys.stderr.write("%s - %s\n" % (self.address_string(), fmt % args))


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "build/web"
    port = int(sys.argv[2]) if len(sys.argv) > 2 else 8095

    if not os.path.isdir(root):
        sys.exit(f"No such directory: {root}")

    os.chdir(root)
    server = ThreadingHTTPServer(("0.0.0.0", port), SpaHandler)
    print(f"Serving {os.getcwd()} on http://0.0.0.0:{port} (SPA fallback on)")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        server.shutdown()


if __name__ == "__main__":
    main()
