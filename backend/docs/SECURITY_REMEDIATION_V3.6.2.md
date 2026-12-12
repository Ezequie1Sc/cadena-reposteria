# Remediación de Seguridad — DulceGestión Backend V3.6.2 (Fase 3)

| ID | Severidad | Hallazgo | Remediación implementada | Evidencia |
|---|---|---|---|---|
| **CRÍTICO-1** | Crítica | `carteras_mp` no persistía ni validaba `aplicacion` (`application_id`), permitiendo operar tarjetas históricas tras cambiar de aplicación nativa | Migración aditiva `d36000200001` (`aplicacion bigint CHECK (aplicacion IS NULL OR aplicacion > 0)`), validación centralizada en `wallet_for()` y persistencia en `ensure_wallet()` antes de llamadas externas; bloqueo `HTTP 409` sin llamadas externas | `test_v362_wallet_provenance.py` |
| **ALTO-1** | Alta | `ValidationError.errors()` y `.json()` exponían secretos en validadores de modelo | Sanitización en `Settings.__init__` reconstruyendo `ValidationError.from_exception_data` con `input="<redacted>"` y `hide_input=True` | `test_alto1_alto2_no_secret_leak...` |
| **ALTO-2** | Alta | Secretos legacy (`mercado_pago_access_token`, `mercado_pago_webhook_secret`, `mercado_pago_native_webhook_secret`) tipados como `str \| None` | Convertidos a `SecretStr \| None` con `repr=False`; `model_dump()` y `model_dump_json()` ya no exponen valores | `test_alto1_alto2_no_secret_leak...` |
| **MEDIO-1** | Media | `mobile/service.py:method_available()` no aplicaba QA allowlist por usuario | Propagación de `actor.id` y uso de `settings.native_payments_available_for(actor_id)` | `test_medio1_mobile_method_available...` |
| **MEDIO-2** | Media | Brechas en pruebas HTTP/PostgreSQL de webhooks con creación deshabilitada, procedencia de cartera y concurrencia multi-perfil | Nuevas pruebas en `test_v362_security_hardening.py` y `test_v362_wallet_provenance.py` | Suite PostgreSQL 18.6 |
| **BAJO-1** | Baja | Aviso LF/CRLF en `docs/FLUTTER_V3.2.2_HANDOFF.md` | Normalizado a CRLF acorde al repositorio | `git diff --check` limpio |
