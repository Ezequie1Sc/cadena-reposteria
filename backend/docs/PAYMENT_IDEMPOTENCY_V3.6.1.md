# Idempotencia y exclusión mutua

Persista el UUID y el pedido antes del POST. El cliente utiliza un UUID independiente para cada alta. La clave de creación enviada a Orders se genera y registra en el backend. Los GET de recuperación usan la clave del cliente y pueden repetirse tras reiniciar Flutter.

El servidor serializa la reserva del pedido y compara el contenido al reproducir un POST. Un intento activo impide cambiar a Checkout Pro o iniciar otro nativo. En cartera, el índice único parcial limita a un alta abierta por cartera. Al perder la respuesta, consulte el GET antes de presentar acciones. El permiso de reintento exige una respuesta terminal compatible y las validaciones transaccionales del nuevo POST.
