#!/usr/bin/env python3
"""Serve only the web export made by build.sh."""

import argparse
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


class PreviewHandler(SimpleHTTPRequestHandler):
    def do_GET(self):
        if self.path == '/':
            self.send_response(302)
            self.send_header('Location', '/recette-catalogue')
            self.end_headers()
            return
        if self.path.split('?', 1)[0].rstrip('/') == '/recette-catalogue':
            self.path = '/index.html'
        super().do_GET()

    def list_directory(self, path):
        self.send_error(404)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('export', type=Path)
    parser.add_argument('--port', type=int, default=3000)
    args = parser.parse_args()
    export = args.export.resolve()
    if not (export / 'mock-backend.js').is_file():
        parser.error('Utiliser le répertoire généré par build.sh.')
    ThreadingHTTPServer(('0.0.0.0', args.port), partial(PreviewHandler, directory=export)).serve_forever()


if __name__ == '__main__':
    main()
