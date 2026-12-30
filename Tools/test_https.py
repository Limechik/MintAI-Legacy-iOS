"""Run from the host build directory with ./tls_test and cacert.pem."""
import http.server
from pathlib import Path
import ssl
import subprocess
import tempfile
import threading


class Handler(http.server.BaseHTTPRequestHandler):
    def check_agent(self):
        assert self.headers.get_all("User-Agent") == [
            "Mozilla/5.0 (iPad; CPU OS 7_1_2 like Mac OS X) AppleWebKit/537.51.2 "
            "(KHTML, like Gecko) Version/7.0 Mobile/11D257 Safari/9537.53"
        ]

    def do_POST(self):
        self.check_agent()
        assert self.rfile.read(int(self.headers["Content-Length"])) == b"{}"
        self.reply()

    def do_GET(self):
        self.check_agent()
        assert self.path in ("/image", "/image-data")
        if self.path == "/image":
            self.send_response(302)
            self.send_header("Location", "/image-data")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        self.reply()

    def reply(self):
        self.send_response(200)
        self.send_header("Content-Length", "2")
        self.end_headers()
        self.wfile.write(b"ok")


def check(roots, url, expected):
    proc = subprocess.run(["./tls_test", str(roots), url], capture_output=True, text=True, timeout=20)
    print(proc.stdout.strip())
    assert expected in proc.stdout, (proc.stdout, proc.stderr)


with tempfile.TemporaryDirectory() as tmp:
    cert, key = Path(tmp, "cert.pem"), Path(tmp, "key.pem")
    subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1",
                    "-subj", "/CN=localhost", "-addext", "subjectAltName=DNS:localhost",
                    "-keyout", key, "-out", cert], check=True, stderr=subprocess.PIPE)
    for version in (ssl.TLSVersion.TLSv1_2, ssl.TLSVersion.TLSv1_3):
        print(version.name)
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.minimum_version = context.maximum_version = version
        context.load_cert_chain(cert, key)
        with http.server.HTTPServer(("127.0.0.1", 0), Handler) as server:
            server.socket = context.wrap_socket(server.socket, server_side=True)
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                url = f"https://localhost:{server.server_port}/"
                check(cert, url, "curl=0 HTTP=200")
                check(cert, url + "image", "curl=0 HTTP=200")
                check("cacert.pem", url, "curl=60 HTTP=0")
                check(cert, url.replace("localhost", "127.0.0.1"), "curl=60 HTTP=0")
                check(cert, url.replace("https:", "http:"), "curl=1 HTTP=0")
            finally:
                server.shutdown()
                thread.join()
