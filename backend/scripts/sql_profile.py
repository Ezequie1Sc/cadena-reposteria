"""Plugin pytest para medir operaciones HTTP locales de forma secuencial."""

import csv
import os
from collections import Counter
from time import perf_counter
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import event
from sqlalchemy.engine import Engine


@pytest.fixture(autouse=True)
def profile(monkeypatch, request):
    original = TestClient.request

    def measured(client, method, url, *args, **kwargs):
        counts = Counter()

        def before(conn, cursor, statement, params, context, many):
            counts[statement.lstrip().split()[0].upper()] += 1

        event.listen(Engine, "before_cursor_execute", before)
        start = perf_counter()
        try:
            response = original(client, method, url, *args, **kwargs)
        finally:
            event.remove(Engine, "before_cursor_execute", before)
        elapsed = round(1000 * (perf_counter() - start), 3)
        with open(
            os.environ["SQL_PROFILE_CSV"], "a", encoding="utf8", newline=""
        ) as handle:
            writer = csv.writer(handle)
            if not handle.tell():
                writer.writerow(
                    [
                        "test",
                        "method",
                        "path",
                        "status",
                        "sql",
                        "select",
                        "writes",
                        "ms",
                    ]
                )
            writer.writerow(
                [
                    request.node.nodeid,
                    method,
                    str(url).split("?")[0],
                    response.status_code,
                    sum(counts.values()),
                    counts["SELECT"],
                    sum(counts[k] for k in ("INSERT", "UPDATE", "DELETE")),
                    elapsed,
                ]
            )
        return response

    monkeypatch.setattr(TestClient, "request", measured)
