"""Verifica el ZIP local sin extraer ni imprimir contenidos sensibles."""
from hashlib import sha256
from pathlib import Path
import re
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
NAME = "DulceGestion-Backend-V3.6.3-Final-Release-Candidate.zip"
PATTERNS = {
    "private-key": rb"-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY",
    "aws": rb"AKIA[A-Z0-9]{16}",
    "provider": rb"APP_USR-\d{10,}-[A-Za-z0-9-]{25,}",
    "jwt": rb"eyJ[\w-]{15,}\.eyJ[\w-]{15,}\.[\w-]{24,}",
}


def verify():
    path = ROOT / NAME
    manifest = (ROOT / (NAME + ".files.sha256")).read_text(encoding="utf8").splitlines()
    expected = {line[66:]: line[:64] for line in manifest}
    if len(expected) != len(manifest):
        raise ValueError("Inventario duplicado")
    with ZipFile(path) as archive:
        if archive.testzip() or archive.namelist() != sorted(expected):
            raise ValueError("ZIP o inventario inconsistente")
        for name, digest in expected.items():
            if name != ".env.example" and re.search(
                r"(^|/)(?:\.\.|\.env[^/]*|\.git|\.venv|__pycache__|\.dg-recovery)(/|$)"
                r"|\.(?:pem|key|pfx|p12|db|sqlite|backup|dump|log|zip|pyc)$", name, re.I
            ):
                raise ValueError(name)
            data = archive.read(name)
            if sha256(data).hexdigest() != digest or data != (ROOT / name).read_bytes():
                raise ValueError(name)
            for category, pattern in PATTERNS.items():
                if re.search(pattern, data):
                    raise ValueError((name, category))
    print(len(expected), path.stat().st_size, sha256(path.read_bytes()).hexdigest())


if __name__ == "__main__":
    verify()
