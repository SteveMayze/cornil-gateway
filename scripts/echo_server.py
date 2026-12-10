"""Stand-in for an app in tests: replies with the path and headers it received, as JSON."""
import json
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer


class Echo(BaseHTTPRequestHandler):
    def do_POST(self):
        # Read the whole upload; if it is cut off (the proxy refused it), give no answer, as a real app would not.
        if self.headers.get("Transfer-Encoding") == "chunked":
            got = self.read_chunked()
        else:
            want = int(self.headers.get("Content-Length") or 0)
            got = len(self.rfile.read(want))
            if got < want:
                return
        if got is None:
            return
        self.reply(got)

    def read_chunked(self):
        """Size of a body sent in pieces without a declared total; None if it was cut off."""
        got = 0
        while True:
            line = self.rfile.readline()
            if not line.strip():
                return None
            size = int(line, 16)
            if len(self.rfile.read(size)) < size or not self.rfile.readline():
                return None
            if size == 0:
                return got
            got += size

    def do_GET(self):
        self.reply(0)

    def reply(self, body_bytes):
        # "header_lists" shows every copy of each header, so a test can tell "replaced" from "appended".
        lists = {k: self.headers.get_all(k) for k in set(self.headers.keys())}
        body = json.dumps({"app": sys.argv[2], "path": self.path, "body_bytes": body_bytes, "headers": dict(self.headers),
                           "header_lists": lists}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


HTTPServer(("127.0.0.1", int(sys.argv[1])), Echo).serve_forever()
