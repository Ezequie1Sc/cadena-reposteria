"""Run from backend with Python 3.12.10 and installed requirements. Uses loopback only."""
import hashlib
import http.client
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ["scripts/render_maintenance.py", "scripts/render_probe.py"]
BASE = "3a38bef6acf7b59b55cb4feb0f671e322575d731"
PY = [sys.executable, "-IB"]


def script_hash(root):
    return hashlib.sha256(b"".join(
        name.encode() + b":" + hashlib.sha256((root / name).read_bytes().replace(b"\r\n", b"\n")).digest()
        for name in SCRIPTS)).hexdigest()


def check(root):
    checks = []
    def verify(condition, label):
        if not condition:
            raise RuntimeError(label)
        checks.append(label)

    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    env = {k: os.environ[k] for k in ("SYSTEMROOT", "TEMP", "TMP", "WINDIR", "LANG") if k in os.environ}
    env.update(RENDER_GIT_COMMIT=BASE, DG_EXPECTED_SHA=BASE, RENDER_GIT_BRANCH="main",
               RENDER_SERVICE_NAME="dulcegestion-staging-v365", DG_MAINTENANCE="locked",
               DG_GUARD_SHA256=script_hash(root), APP_ENV="staging", PORT=str(port),
               PYTHON_VERSION="3.12.10", WEB_CONCURRENCY="1")

    def run(args, **changes):
        return subprocess.run(PY + args, cwd=root, env=dict(env, **changes),
                              capture_output=True, timeout=55)

    build = [SCRIPTS[0], "build"]
    start = [SCRIPTS[0], "start"]
    first = run(build)
    verify(first.returncode == 0, "valid build " + first.stderr.decode(errors="replace"))
    verify(run(build, RENDER_GIT_COMMIT="0"*40).returncode != 0, "wrong build SHA")
    for k, v in [
        ("RENDER_GIT_COMMIT", "0"*40), ("DG_EXPECTED_SHA", ""), ("RENDER_GIT_BRANCH", "other"),
        ("RENDER_SERVICE_NAME", "dulcegestion-staging"), ("DG_MAINTENANCE", "off"),
        ("APP_ENV", "production"), ("WEB_CONCURRENCY", "2"), ("PORT", "0"),
        ("PYTHON_VERSION", "3.13.0"), ("DATABASE_URL", "dummy"), ("SUPABASE_URL", "dummy"),
        ("MP_NATIVE_ACCESS_TOKEN", "dummy"), ("MERCADO_PAGO_ENABLED", "true"),
        ("JWT_SECRET_KEY", "dummy"), ("DG_GUARD_SHA256", "0"*64),
    ]:
        result = run(start, **{k: v})
        verify(result.returncode != 0 and b"guard rejected" in result.stderr, k)
    verify(run(build, DG_EXPECTED_SHA="abc", RENDER_GIT_COMMIT="abc").returncode != 0, "short SHA")
    for name in ["requirements.txt", "app/main.py", *SCRIPTS]:
        path = root / name
        original = path.read_bytes()
        path.write_bytes(original + b"\n")
        verify(run(build).returncode != 0, "tamper " + name)
        path.write_bytes(original)
    (root / ".env").touch()
    verify(run(build).returncode != 0, "dotenv")
    (root / ".env").unlink()
    probe = root / SCRIPTS[1]
    source = probe.read_text(encoding="utf8")
    for action, expected in [
        ("import socket; socket.create_connection(('127.0.0.1',1))", 67),
        ("psycopg.connect()", 68), ("threading.Thread().start()", 68),
        ("import subprocess; subprocess.run(['never'])", 67),
    ]:
        code = source.replace("from app.main import app", action)
        verify(run(["-c", code]).returncode == expected, action)
    verify(run(["-c", source.replace('!= "3.6.5"', '!= "3.6.4"')]).returncode == 69, "version")
    verify(run([SCRIPTS[1]]).stdout.strip() == b"V3.6.5", "real import")
    # Exercise the actual entry point, replacing only the public bind address.
    harness = """
import runpy,sys,uvicorn
serve=uvicorn.run
def local(app,**kw):
    if kw['host']!='0.0.0.0' or kw['lifespan']!='off' or kw['ws']!='none':
        raise RuntimeError('unsafe settings')
    kw['host']='127.0.0.1'
    serve(app,**kw)
uvicorn.run=local
sys.argv=sys.argv[1:]
runpy.run_path(sys.argv[0],run_name='__main__')
"""
    proc = subprocess.Popen(PY + ["-c", harness] + start, cwd=root, env=env)
    try:
        for _ in range(550):
            if proc.poll() is not None:
                raise RuntimeError("server startup")
            try:
                socket.create_connection(("127.0.0.1", port), timeout=.3).close()
                break
            except OSError:
                time.sleep(.1)
        else:
            raise RuntimeError("timeout")
        for method, path in [
            ("GET", "/health"), ("GET", "/health/"), ("GET", "/%68ealth"), ("GET", "/health?a=1"),
            ("HEAD", "/health"), ("POST", "/health"), ("OPTIONS", "/health"), ("GET", "/health/database"),
            ("GET", "/"), ("GET", "/openapi.json"), ("GET", "/docs"), ("GET", "/movil/pagos/capacidades"),
            ("POST", "/movil/checkout"), ("POST", "/movil/pedidos/1/pagos-nativos"),
            ("POST", "/movil/cartera/tarjetas"), ("DELETE", "/movil/cartera/tarjetas/1"),
            ("POST", "/webhooks/mercado-pago/checkout-api"), ("PATCH", "/x"), ("PUT", "/x"),
            ("WS", "/health"), ("WS", "/ws"),
        ]:
            conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
            ws = method == "WS"
            headers = {"Connection": "Upgrade", "Upgrade": "websocket",
                       "Sec-WebSocket-Key": "dGhlIHNhbXBsZSBub25jZQ==", "Sec-WebSocket-Version": "13"} if ws else {}
            conn.request("GET" if ws else method, path, headers=headers)
            response = conn.getresponse()
            ok = method == "GET" and path == "/health"
            expected = {"mode": "maintenance", "status": "ok", "version": "3.6.5"} if ok else {"detail": "Maintenance"}
            body = response.read()
            verify(response.status == (200 if ok else 503) and response.getheader("Cache-Control") == "no-store"
                   and (method == "HEAD" or json.loads(body) == expected), method + " " + path)
            conn.close()
    finally:
        proc.terminate()
        proc.wait(timeout=10)
    print("PASS", len(checks), "DG_GUARD_SHA256=" + env["DG_GUARD_SHA256"])


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder:
        root = Path(folder)
        shutil.copytree(ROOT / "app", root / "app", ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
        (root / "scripts").mkdir()
        for name in ["requirements.txt", *SCRIPTS]:
            shutil.copyfile(ROOT / name, root / name)
        check(root)
