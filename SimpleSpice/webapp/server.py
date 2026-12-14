import argparse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
from urllib.parse import parse_qs, urlsplit
from engine import analyze
from board_uart import BoardError, ports
from compiler import read_latest_artifact

STATIC = Path(__file__).resolve().parent
ASSETS = {'/': ('index.html', 'text/html'), '/style.css': ('style.css', 'text/css'),
          '/app.js': ('app.js', 'text/javascript'), '/circuit.js': ('circuit.js', 'text/javascript')}


class Handler(BaseHTTPRequestHandler):
    def send(self, code, mime, data, extra_headers=None):
        self.send_response(code)
        ct = mime if mime.startswith('application/octet-stream') else mime + '; charset=utf-8'
        self.send_header('Content-Type', ct)
        self.send_header('Content-Length', str(len(data)))
        self.send_header('Cache-Control', 'no-store')
        if extra_headers:
            for k, v in extra_headers.items():
                self.send_header(k, v)
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        parsed = urlsplit(self.path)
        path = parsed.path
        if path == '/api/ports':
            try:
                data, code = {'ports': ports()}, 200
            except Exception as e:
                data, code = {'error': str(e)}, 503
            return self.send(code, 'application/json', json.dumps(data).encode())

        if path.startswith('/api/artifact/latest/'):
            kind = path[len('/api/artifact/latest/'):]
            art = read_latest_artifact(kind)
            if not art:
                return self.send(404, 'application/json',
                                 json.dumps({'error': '尚无编译产物，请先运行一次分析'}).encode())
            filename, mime, data = art
            qs = parse_qs(parsed.query)
            extra = {}
            if qs.get('download') == ['1'] or mime == 'application/octet-stream':
                extra['Content-Disposition'] = f'attachment; filename="{filename}"'
            else:
                extra['Content-Disposition'] = f'inline; filename="{filename}"'
            return self.send(200, mime, data, extra)

        asset = ASSETS.get(path)
        if not asset:
            return self.send_error(404)
        self.send(200, asset[1], (STATIC / asset[0]).read_bytes())

    def do_POST(self):
        if self.path != '/api/run':
            return self.send_error(404)
        try:
            if self.headers.get_content_type() != 'application/json':
                raise ValueError('需要 application/json')
            size = int(self.headers.get('Content-Length', '0'))
            if not 0 < size <= 8192:
                raise ValueError('请求长度无效')
            p = json.loads(self.rfile.read(size))
        except (ValueError, UnicodeError) as e:
            return self.send(400, 'application/json', json.dumps({'error': str(e)}).encode())
        try:
            if isinstance(p, dict) and 'params' in p:
                result = analyze(p['params'], p.get('mode') or 'basys3', p.get('port'))
            else:
                result = analyze(p, 'basys3')
            code = 200
        except BoardError as e:
            code, result = 502, dict(error=str(e), uart=e.trace)
        except ValueError as e:
            code, result = 400, dict(error=str(e))
        except Exception as e:
            code, result = 500, dict(error=str(e))
        self.send(code, 'application/json', json.dumps(result, allow_nan=False).encode())


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--port', type=int, default=8765)
    port = parser.parse_args().port
    httpd = ThreadingHTTPServer(('127.0.0.1', port), Handler)
    print(f'SimpleSpice: http://127.0.0.1:{httpd.server_port}/', flush=True)
    httpd.serve_forever()
