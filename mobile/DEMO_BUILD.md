# Compilaciones móviles autorizadas

| Variante | Flavor | Package | Backend | Google | Native Sandbox | Checkout Pro |
|---|---|---|---|---|---|---|
| Normal demostración | `demo` | `com.dulcegestion.mobile` | Staging | Sí | Sí | No se ofrece |
| QA interna | `staging` | `com.dulcegestion.mobile.staging` | Staging | No | Sí | Según backend |
| Normal comercial (futura) | `production` | `com.dulcegestion.mobile` | Production | Sí | No | Según backend |

`APP_ENV`, `API_BASE_URL`, el flavor y el package deben coincidir. Cualquier otra
combinación bloquea el arranque («Configuración inválida»).

## Normal de demostración

```bash
flutter build apk --flavor demo \
  --dart-define=APP_ENV=demo \
  --dart-define=API_BASE_URL=https://dulcegestion-staging-v365.onrender.com \
  --dart-define=GOOGLE_WEB_CLIENT_ID=<WEB_CLIENT_ID>.apps.googleusercontent.com
```

## QA interna

```bash
flutter build apk --flavor staging \
  --dart-define=APP_ENV=staging \
  --dart-define=API_BASE_URL=https://dulcegestion-staging-v365.onrender.com
```

Las variantes `demo` y `production` comparten package: no pueden instalarse a la vez.
Instalar una sobre otra exige la misma firma; si difiere, Android pide desinstalar
la anterior (se pierden sus datos locales, no los del servidor).
