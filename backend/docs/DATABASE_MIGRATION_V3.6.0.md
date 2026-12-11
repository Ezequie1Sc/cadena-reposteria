# Migración financiera privada

La revisión d36000100001 parte de d35000100001. Añade el discriminador producto en gestion_interna.intentos_mp y crea carteras_mp, tarjetas_mp y altas_tarjeta_mp. Las claves externas vinculan cartera con cliente local e inscripción con tarjeta. Dos restricciones únicas separan identidades por comercio y ambiente. Un índice parcial impide dos tarjetas predeterminadas y otro impide dos altas abiertas en una cartera.

Las tablas nuevas tienen RLS habilitado y revocaciones para PUBLIC y, cuando existen, anon y authenticated. Verificar en el entorno destino que gestion_interna queda fuera de los esquemas publicados por PostgREST y que el rol del backend tiene los privilegios efectivos esperados. La configuración de Supabase de producción queda pendiente de verificación autorizada.

El downgrade adquiere bloqueos y aborta si existen carteras o intentos nativos. Esos registros constituyen trazabilidad financiera y deben conservarse.
