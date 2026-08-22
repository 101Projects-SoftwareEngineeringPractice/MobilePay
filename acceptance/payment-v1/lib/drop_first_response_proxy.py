#!/usr/bin/env python3
import argparse
import http.client
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

parser = argparse.ArgumentParser()
parser.add_argument("--upstream-port", type=int, required=True)
parser.add_argument("--port-file", required=True)
args = parser.parse_args()
drop_lock = threading.Lock()
drop_mutation_responses = True

class Handler(BaseHTTPRequestHandler):
    def relay(self):
        global drop_mutation_responses
        if self.path == "/__allow_responses":
            with drop_lock:
                drop_mutation_responses = False
            self.send_response(204)
            self.end_headers()
            return
        body = self.rfile.read(int(self.headers.get("Content-Length", "0")))
        connection = http.client.HTTPConnection("127.0.0.1", args.upstream_port, timeout=30)
        headers = {key: value for key, value in self.headers.items() if key.lower() != "host"}
        connection.request(self.command, self.path, body=body, headers=headers)
        response = connection.getresponse()
        payload = response.read()
        should_drop = False
        if self.command == "POST" and self.path == "/assets/funds-mutations":
            with drop_lock:
                should_drop = drop_mutation_responses
        if should_drop:
            self.close_connection = True
            return
        self.send_response(response.status)
        for key, value in response.getheaders():
            if key.lower() not in ("connection", "transfer-encoding", "content-length"):
                self.send_header(key, value)
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    do_GET = relay
    do_POST = relay
    def log_message(self, *_):
        pass

server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
with open(args.port_file, "w", encoding="utf-8") as output:
    output.write(str(server.server_port))
server.serve_forever()
