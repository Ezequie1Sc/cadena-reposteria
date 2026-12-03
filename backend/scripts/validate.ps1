$ErrorActionPreference = 'Stop'
Push-Location (Join-Path $PSScriptRoot '..')
try {
    $python = Join-Path $PWD '.venv\Scripts\python.exe'
    if (-not (Test-Path $python)) { throw 'Crea .venv con Python 3.12 e instala requirements-dev.txt.' }
    if (-not $env:TEST_DATABASE_URL) { throw 'Define TEST_DATABASE_URL para reposteria_audit_test local.' }
    $env:RUN_POSTGRES_INTEGRATION_TESTS = '1'
    & $python -m pip check
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    & $python -m pytest -q --tb=short
    exit $LASTEXITCODE
} finally { Pop-Location }
