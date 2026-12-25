#!/usr/bin/env python3
"""Mirror HTTP in sola lettura per il netinstall, con Range (ripresa dei download).
Uso: netinstall-mirror.py ROOT [BIND] [PORT]. Serve solo manifest.json, manifest.sig e blobs/<sha256>."""
import http.server, os, re, sys

ROOT = os.path.realpath(sys.argv[1])
BIND = sys.argv[2] if len(sys.argv) > 2 else "127.0.0.1"
PORT = int(sys.argv[3]) if len(sys.argv) > 3 else 8099
OK = re.compile(r"/[A-Za-z0-9_-]+/(manifest\.json|manifest\.sig|blobs/[0-9a-f]{64})")


class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    timeout = 60

    def do_HEAD(self):
        self.serve(False)

    def do_GET(self):
        self.serve(True)

    def serve(self, body):
        if not OK.fullmatch(self.path):
            return self.send_error(404)
        try:
            f = open(ROOT + self.path, "rb")
        except OSError:
            return self.send_error(404)
        with f:
            size = os.fstat(f.fileno()).st_size
            start = 0
            m = re.fullmatch(r"bytes=(\d+)-", self.headers.get("Range", ""))
            if m:
                start = int(m[1])
                if start >= size:
                    return self.send_error(416)
                self.send_response(206)
                self.send_header("Content-Range", f"bytes {start}-{size - 1}/{size}")
            else:
                self.send_response(200)
            self.send_header("Accept-Ranges", "bytes")
            self.send_header("Content-Length", str(size - start))
            self.end_headers()
            if body:
                try:
                    self.connection.settimeout(60)
                    self.connection.sendfile(f, start)
                except OSError:
                    self.close_connection = True


http.server.ThreadingHTTPServer((BIND, PORT), H).serve_forever()
