# Migración y recuperación

La revisión d35000100001 depende de d34000100001. Crea identidades_google, desafios_google, sesiones_usuario y tokens_renovacion en gestion_interna. El identificador Google y el usuario son únicos en la relación de identidad. Las sesiones tienen índice por usuario y los secretos por sesión. Las relaciones con usuario y sesión tienen eliminación en cascada. Los secretos utilizados permanecen hasta la retirada de la familia para detectar reuso.

Antes de desplegar, respalda Supabase y ensaya restauración en un proyecto aislado. Verifica que Alembic parte de d34000100001, que gestion_interna sigue fuera de los esquemas expuestos y que el rol de aplicación tiene los permisos necesarios en las cuatro tablas. Aplica primero la migración con una conexión autorizada para DDL y después el código en Render. Verifica /health, /health/database, login tradicional, rotación y recuperación de checkout antes de habilitar proveedores.

Para revertir la aplicación conserva las tablas y vuelve al código anterior. El downgrade de esquema toma bloqueos exclusivos y exige que no existan identidades ni sesiones. Con datos nuevos el downgrade se detiene para preservar las cuentas. Una restauración completa requiere acordar cómo preservar las operaciones posteriores al respaldo.
