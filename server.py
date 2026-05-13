"""
server.py  –  tiny HTTP bridge between the HTML GUI and lexer.exe
Run:  python server.py
Then open:  http://localhost:8000
"""

import http.server, socketserver, json, subprocess, os, sys

PORT   = 8000
# The compiled executable lives next to this script
EXE    = os.path.join(os.path.dirname(__file__), "lexer.exe")

class Handler(http.server.BaseHTTPRequestHandler):

    def log_message(self, *a): pass          # silence request noise

    # ── Serve static files ────────────────────────────────────────
    def do_GET(self):
        path = "index.html" if self.path in ("/", "/index.html") else self.path.lstrip("/")
        full = os.path.join(os.path.dirname(__file__), path)
        if os.path.isfile(full):
            with open(full, "rb") as f:
                data = f.read()
            ct = "text/html" if full.endswith(".html") else "text/plain"
            self.send_response(200)
            self.send_header("Content-Type", ct)
            self.end_headers()
            self.wfile.write(data)
        else:
            self.send_response(404); self.end_headers()

    # ── Handle analysis request ───────────────────────────────────
    def do_POST(self):
        if self.path != "/analyze":
            self.send_response(404); self.end_headers(); return

        length  = int(self.headers.get("Content-Length", 0))
        body    = self.rfile.read(length)
        payload = json.loads(body)

        mode  = payload.get("mode", "1")       # "1".."4"
        text  = payload.get("text", "")

        # Build stdin: first line = mode number, then the text
        stdin_data = f"{mode}\n{text}\n"

        try:
            proc = subprocess.run(
                [EXE],
                input=stdin_data,
                capture_output=True,
                text=True,
                timeout=5
            )
            output = proc.stdout or proc.stderr or "(no output)"
        except FileNotFoundError:
            output = f"ERROR: lexer.exe not found at {EXE}\nRun:  flex lexer.l  then  gcc lex.yy.c -o lexer.exe"
        except Exception as e:
            output = f"ERROR: {e}"

        resp = json.dumps({"output": output}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(resp)

    def do_OPTIONS(self):
        self.send_response(200)
        self.send_header("Access-Control-Allow-Origin",  "*")
        self.send_header("Access-Control-Allow-Methods", "POST, GET, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.end_headers()

if __name__ == "__main__":
    os.chdir(os.path.dirname(os.path.abspath(__file__)))
    print(f"✅  Server running →  http://localhost:{PORT}")
    print(f"    Executable   →  {EXE}")
    with socketserver.TCPServer(("", PORT), Handler) as srv:
        srv.serve_forever()
