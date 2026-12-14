"""Temporary Render maintenance server. Never routes requests to FastAPI."""
import os
import re
import subprocess
import sys
from hashlib import sha256
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROBE = ROOT / "scripts" / "render_probe.py"
APP_HASH = "9b6c68b0b8fa2b92211025ac73a5317f3d1d4565230368684f2494490b65bd03"
FORBIDDEN = ("MP_", "MERCADO_PAGO_", "SUPABASE_", "DATABASE_", "MIGRATION_",
             "JWT_", "PG", "SMTP_", "UVICORN_", "ALEMBIC_")


def require(ok, category):
    if not ok:
        raise SystemExit(f"Maintenance guard rejected {category}")


def fingerprint(paths):
    digest = sha256()
    for path in sorted(paths, key=lambda item: item.relative_to(ROOT).as_posix()):
        require(not path.is_symlink(), "symlink")
        raw = path.read_bytes()
        if path.suffix in (".py", ".txt"):
            raw = raw.replace(b"\r\n", b"\n")
        digest.update(path.relative_to(ROOT).as_posix().encode() + b":" + sha256(raw).digest())
    return digest.hexdigest()


def guard():
    env = os.environ
    require(sys.flags.isolated and sys.dont_write_bytecode and Path.cwd().resolve() == ROOT, "runtime")
    expected = env.get("DG_EXPECTED_SHA", "")
    require(re.fullmatch("[0-9a-f]{40}", expected) and expected == env.get("RENDER_GIT_COMMIT"), "SHA")
    required = {
        "RENDER_GIT_BRANCH": "main", "RENDER_SERVICE_NAME": "dulcegestion-staging-v365",
        "APP_ENV": "staging", "DG_MAINTENANCE": "locked",
        "PYTHON_VERSION": "3.12.10", "WEB_CONCURRENCY": "1",
    }
    require(sys.version_info[:3] == (3, 12, 10) and
            all(env.get(k) == v for k, v in required.items()), "configuration")
    require(not any(k.upper().startswith(FORBIDDEN) for k in env), "environment")
    require(not (ROOT / ".env").exists() and not Path("/etc/secrets/.env").exists(), "dotenv")
    require(fingerprint([Path(__file__).resolve(), PROBE]) == env.get("DG_GUARD_SHA256"), "scripts")
    app = ROOT / "app"
    files = list(app.rglob("*"))
    require(not app.is_symlink() and not any(f.is_symlink() for f in files), "app layout")
    require(fingerprint([p for p in files if p.is_file()] + [ROOT / "requirements.txt"]) == APP_HASH,
            "application fingerprint")
    return expected


async def barrier(scope, receive, send):
    from starlette.responses import JSONResponse

    if scope["type"] == "websocket":
        await send({"type": "websocket.close", "code": 1008})
        return
    if scope["type"] != "http":
        raise RuntimeError("HTTP only")
    ok = (scope["method"] == "GET" and scope["raw_path"] == b"/health"
          and not scope["query_string"] and not any(k.lower() == b"upgrade" for k, _ in scope["headers"]))
    body = ({"status": "ok", "version": "3.6.5", "mode": "maintenance"}
            if ok else {"detail": "Maintenance"})
    await JSONResponse(body, 200 if ok else 503, headers={"Cache-Control": "no-store"})(scope, receive, send)


def main():
    require(sys.argv[1:] in (["build"], ["start"]), "command")
    commit = guard()
    if sys.argv[1] == "build":
        print("Build verified", commit)
        return
    port = os.environ.get("PORT", "")
    require(re.fullmatch("[0-9]{1,5}", port) and 1024 <= int(port) <= 65535, "port")
    clean = {k: os.environ[k] for k in ("SYSTEMROOT", "WINDIR", "TEMP", "TMP", "LANG") if k in os.environ}
    result = subprocess.run([sys.executable, "-I", "-B", str(PROBE)], cwd=ROOT,
                            env=clean, timeout=45, capture_output=True, stdin=subprocess.DEVNULL)
    require(result.returncode == 0 and result.stdout.strip() == b"V3.6.5", "isolated import")
    import uvicorn

    print("Verified", commit, "V3.6.5 maintenance", flush=True)
    uvicorn.run(barrier, host="0.0.0.0", port=int(port), workers=1, lifespan="off",
                ws="none", http="h11", proxy_headers=False, access_log=False, server_header=False)


if __name__ == "__main__":
    main()
