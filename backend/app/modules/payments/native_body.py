"""Admite únicamente JSON pequeño en las rutas que reciben tokens."""
import re

from starlette.datastructures import Headers
from starlette.responses import JSONResponse


class NativeBodyLimit:
    paths = re.compile(r"/movil/(?:pedidos/[^/]+/pagos-nativos|cartera/tarjetas)/?$")
    limit = 4096

    def __init__(self, app):
        self.app = app

    async def __call__(self, scope, receive, send):
        if (scope["type"] != "http" or scope["method"] != "POST"
                or not self.paths.fullmatch(scope["path"])):
            return await self.app(scope, receive, send)
        media = Headers(scope=scope).get("content-type", "").partition(";")[0].strip().lower()
        if media != "application/json":
            return await JSONResponse({"detail":"Se requiere JSON"}, status_code=415)(scope, receive, send)
        body = bytearray()
        while True:
            message = await receive()
            if message["type"] == "http.disconnect":
                return
            chunk = message.get("body", b"")
            if len(body) + len(chunk) > self.limit:
                return await JSONResponse({"detail":"Solicitud demasiado grande"}, status_code=413)(scope, receive, send)
            body.extend(chunk)
            if not message.get("more_body"):
                break

        delivered = False
        async def replay():
            nonlocal delivered
            if delivered:
                return await receive()
            delivered = True
            data = bytes(body)
            body.clear()
            return {"type":"http.request","body":data,"more_body":False}

        await self.app(scope, replay, send)
