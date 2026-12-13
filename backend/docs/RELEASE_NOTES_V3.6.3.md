# DulceGestión Backend 3.6.3 · Notas de entrega

Candidata local para revisión. Añade contexto financiero y cierre explícito de claves sin envío en pagos nativos y altas de tarjeta. Preserva GET de recuperación, Checkout Pro y estructuras de creación anteriores. La referencia nueva se exige al resolver. Los cambios de elegibilidad y la huella de uso único pueden producir 409 ante intentos previamente admitidos con historial incompatible, reserva inconsistente o token usado. El cliente conserva la referencia y solicita revisión.

Requiere migración d36000300001 previa y coordinación de todos los escritores. No incorpora dependencias, secretos ni variables de entorno nuevas. Sin cambios en Flutter, Angular o infraestructura. Las especificaciones históricas versionadas se conservaron. La especificación genérica representa el perfil con administración habilitada.
