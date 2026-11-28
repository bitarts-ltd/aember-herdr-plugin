"""A stand-in for Aember's server, for tests/run-tests.sh.

Answers GET /agents with a project, two files the agent changed and one
unsaved file, and POST /agents/session-start with the project. Logs
each request's method, path, Authorization header and body, one line
each, to the log file given.
"""

import json
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer

port = int(sys.argv[1])
log = sys.argv[2]


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def answer(self, body):
        data = json.dumps(body).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def record(self, body=""):
        if self.path == "/ping":
            return
        with open(log, "a") as file:
            file.write(f"{self.command} {self.path} {self.headers.get('Authorization', '')} {body}\n")

    def do_GET(self):
        self.record()
        if self.path.startswith("/agents"):
            self.answer({
                "project": "/p/site", "name": "site", "unsaved": 1,
                "agent": {
                    "client": "codex-mcp-client", "sessions": ["s1"], "operations": 3,
                    "files": [{"path": "a.swift"}, {"path": "b.swift"}],
                    "last_operation": "OP-7",
                },
            })
        else:
            self.answer({})

    def do_POST(self):
        length = int(self.headers.get("Content-Length", 0))
        body = self.rfile.read(length).decode()
        self.record(body)
        self.answer({"project": "/p/site", "name": "site", "opened": True})


HTTPServer(("127.0.0.1", port), Handler).serve_forever()
