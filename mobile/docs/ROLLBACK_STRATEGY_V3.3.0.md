# Estrategia de rollback · 3.3.0+16

## Puntos de restauración

| Punto | Ubicación | Verificación |
|---|---|---|
| Respaldo previo a Git | `Downloads/DulceGestion-Backups/V3.2.5+14-pre-git-20261217/DulceGestion-Mobile-V3.2.5+14-source.tar.gz` | `SHA256SUMS.txt` (`972546aa…cdd88`) e `inventory-sha256.txt` con 555 archivos |
| Línea base Git | Etiqueta `v3.2.5+14-baseline` (commit `6fb39c0`, rama `main`) | `git show v3.2.5+14-baseline` |
| Desarrollo 3.3.0 | Rama `feat/mobile-v3.3.0-secure-payment-experience` | `git log main..HEAD` |

`main` no se ha modificado desde la línea base.

## Procedimientos

**Código (local):**
```powershell
git switch main                                  # vuelve a 3.2.5+14 sin perder la rama
git diff v3.2.5+14-baseline -- lib android       # ver diferencias
git revert <commit>                              # deshacer un commit puntual en la rama
```
No usar `reset --hard` sobre la rama de trabajo sin una copia.

**Restaurar el respaldo completo** en una carpeta nueva, nunca sobre el proyecto:
```powershell
mkdir C:\restauracion; tar -xzf DulceGestion-Mobile-V3.2.5+14-source.tar.gz -C C:\restauracion
```
Después comprobar los hashes con `sha256sum -c` sobre el inventario.

**Dispositivo:** desinstalar `com.dulcegestion.mobile.staging` e instalar el APK 3.2.x anterior. `versionCode` 16 es mayor que 14, así que Android exige desinstalar antes de instalar.

**Journal financiero:** el formato no cambió (`schemaVersion 1`, mismos estados). Una versión 3.2.x puede leer un journal escrito por 3.3.0. Las entradas con `previousIdempotencyKey` ya eran válidas en 3.2.4+. No hace falta migración ni borrado. Nunca borrar el journal para «resolver» un rollback.

**Backend:** 3DS se desactiva sin cambios en la app manteniendo o restaurando `MOBILE_VALIDATED=False` (`NO_DISPONIBLE` → la app oculta el desafío y `POST …/3ds` → 503). La ventana de laboratorio se cierra apagando su interruptor.

## Criterios para revertir

- Una prueba de la suite de 283 falla tras un cambio.
- La homologación física detecta una fuga de sesión, un cobro duplicado o éxito sin `APROBADO` + `CONFIRMADO`.
- Discrepancias de conteos comerciales en Staging.
