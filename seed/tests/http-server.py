#!/usr/bin/env python3
"""Fixture server for the Fetch/Post compare tests.

Serves fixed pages on 127.0.0.1:18123 while compare.sh runs, so a
Fetch or Post test has a real server to talk to in both
interpreters. Started by compare.sh before the tests and killed
after them; also handy on its own for a live check.

Endpoints:
  GET /page.txt   a two-line page: "hello world" and "second line"
  GET /page-utf8  a two-line page with non-ASCII text: "café" and "Montréal"
  GET /bad-utf8   a page whose bytes are not valid UTF-8
  GET /big.txt    70000 bytes of "x" (over the default 65536 cap)
  GET /slow       waits 3 seconds, then a one-line page
  GET /modules/<name>.t  a module from the package registry
                  (pkg-registry/modules/ beside this file)
  GET anything else -> 404
  POST /echo      answers "got: <body>", or "got nothing" for an
                  empty body
  POST anything else -> 404
"""
import os
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = 18123


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def _send(self, body):
        data = body.encode('utf-8')
        try:
            self.send_response(200)
            self.send_header('Content-Type', 'text/plain')
            self.send_header('Content-Length', str(len(data)))
            self.end_headers()
            self.wfile.write(data)
        except (BrokenPipeError, ConnectionResetError):
            pass

    def _send_bytes(self, data):
        try:
            self.send_response(200)
            self.send_header('Content-Type', 'text/plain')
            self.send_header('Content-Length', str(len(data)))
            self.end_headers()
            self.wfile.write(data)
        except (BrokenPipeError, ConnectionResetError):
            pass

    def _missing(self):
        self.send_response(404)
        self.send_header('Content-Length', 0)
        self.end_headers()

    def do_GET(self):
        if self.path == '/page.txt':
            self._send('hello world\nsecond line\n')
        elif self.path == '/page-utf8':
            self._send('café\nMontréal\n')
        elif self.path == '/bad-utf8':
            # 0xff is a lone byte no UTF-8 sequence can hold.
            self._send_bytes(b'caf\xff\nsecond line\n')
        elif self.path == '/big.txt':
            self._send('x' * 70000 + '\n')
        elif self.path == '/slow':
            time.sleep(3)
            self._send('slow page\n')
        elif self.path.startswith('/modules/'):
            # A module from the package registry: the file
            # pkg-registry/modules/<name>.t beside this server.
            # The name is one plain file name: no slashes, no
            # going up, so a visitor cannot read outside it.
            name = self.path[len('/modules/'):]
            if not name or '/' in name or name in ('.', '..'):
                self._missing()
            else:
                here = os.path.dirname(os.path.abspath(__file__))
                path = os.path.join(here, 'pkg-registry', 'modules', name)
                try:
                    with open(path, 'rb') as f:
                        self._send_bytes(f.read())
                except OSError:
                    self._missing()
        else:
            self._missing()

    def do_POST(self):
        length = int(self.headers.get('Content-Length') or 0)
        body = self.rfile.read(length).decode('utf-8') if length else ''
        if self.path == '/echo':
            self._send('got: ' + body if body else 'got nothing')
        else:
            self._missing()


if __name__ == '__main__':
    server = ThreadingHTTPServer(('127.0.0.1', PORT), Handler)
    print('fixture server on 127.0.0.1:%d' % PORT, flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
