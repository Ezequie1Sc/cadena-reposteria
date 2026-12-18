import 'package:dulcegestion_mobile/features/payments/data/commercial_payment.dart';
import 'package:flutter_test/flutter_test.dart';

/// Reproduce el defecto del dispositivo físico (2026-12-17, $610 MXN):
/// al elegir «Pagar con tarjeta nueva» con el mismo carrito de una compra
/// nativa anterior ya concluida, la app retomaba esa referencia en modo
/// consulta («Verificando el pago») y nunca abría el formulario de tarjeta.
void main() {
  const cart = '[{"producto_id":7,"cantidad":2}]';

  PurchaseReference oldNative({int? order = 41}) => PurchaseReference.begin(
        10,
        'MERCADO_PAGO',
        cart,
        mode: PurchaseMode.newCard,
      ).withIds(order: order);

  Future<PreviousPurchase> decide(
    List<PurchaseReference> entries, {
    Set<int> pending = const {},
    int quote = 99,
  }) =>
      findPreviousPurchase(
        entries: entries,
        quote: quote,
        cart: cart,
        hasPendingPayment: (order) async => pending.contains(order),
      );

  test(
      'Compra nativa anterior concluida con el mismo carrito: '
      'la compra nueva inicia y la referencia vieja se descarta', () async {
    final old = oldNative();
    final r = await decide([old]);
    expect(r.reference, isNull, reason: 'Debe abrirse el formulario nuevo');
    expect(r.stale, [old]);
  });

  test('Compra nativa con operación financiera pendiente: se retoma', () async {
    final old = oldNative();
    final r = await decide([old], pending: {41});
    expect(r.reference, same(old));
    expect(r.stale, isEmpty);
  });

  test('Referencia sin pedido confirmado (mismo carrito): se retoma', () async {
    final unconfirmed = oldNative(order: null);
    final r = await decide([unconfirmed]);
    expect(r.reference, same(unconfirmed));
  });

  test('Misma cotización con pedido no nativo: se retoma', () async {
    final spei =
        PurchaseReference.begin(99, 'SPEI', cart, mode: PurchaseMode.spei)
            .withIds(order: 5);
    final r = await decide([spei]);
    expect(r.reference, same(spei));
  });

  test('Una referencia concluida no oculta otra pendiente del mismo carrito',
      () async {
    final done = oldNative(order: 41);
    final live = oldNative(order: 42);
    final r = await decide([done, live], pending: {42});
    expect(r.reference, same(live));
    expect(r.stale, [done]);
  });

  test('Carrito distinto sin cotización común: compra nueva', () async {
    final other = PurchaseReference.begin(
      10,
      'MERCADO_PAGO',
      '[{"producto_id":1,"cantidad":1}]',
      mode: PurchaseMode.newCard,
    ).withIds(order: 41);
    final r = await decide([other]);
    expect(r.reference, isNull);
    expect(r.stale, isEmpty);
  });
}
