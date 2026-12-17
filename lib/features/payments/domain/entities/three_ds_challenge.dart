import 'dart:convert';

/// Resultado clasificado de `POST /movil/pedidos/{oid}/pagos-nativos/{pid}/3ds`
/// (contrato Flutter V3.2.5 · Backend V3.6.5, sección «Contrato HTTP del POST 3ds»).
///
/// Ninguna variante acredita un pago. Solo [ThreeDsChallengePage] puede
/// presentarse, y únicamente tras superar [ThreeDsChallengePage.classify].
sealed class ThreeDsChallengeResult {
  const ThreeDsChallengeResult();
}

/// HTTP 200 `text/html` verificado: iframe efímero con su vencimiento.
final class ThreeDsChallengePage extends ThreeDsChallengeResult {
  const ThreeDsChallengePage({
    required this.html,
    required this.expiresAt,
    required this.protectionHeaders,
  });

  /// Documento HTML original (UTF-8). Nunca se registra ni se persiste.
  final String html;

  /// Límite local `X-3DS-Expires-At` (UTC). Cerrar la vista al vencer.
  final DateTime expiresAt;

  /// Encabezados de protección originales que la vista nativa reproduce en la
  /// respuesta sintética (`WebResourceResponse`). Nunca incluye autenticación
  /// ni `Set-Cookie`.
  final Map<String, String> protectionHeaders;

  static const String challengeHost = 'www.mercadopago.com.mx';
  static const int maxBodyBytes = 16 * 1024;

  static const List<String> _forwarded = [
    'cache-control',
    'content-security-policy',
    'referrer-policy',
    'x-content-type-options',
    'x-3ds-expires-at',
  ];

  /// Clasifica la respuesta por código HTTP y tipo MIME antes de mirar el
  /// cuerpo. Rechaza cualquier respuesta sin las protecciones exigidas.
  static ThreeDsChallengeResult classify({
    required int statusCode,
    required Map<String, List<String>> headers,
    required List<int> body,
    required DateTime now,
  }) {
    final h = <String, List<String>>{
      for (final e in headers.entries) e.key.toLowerCase(): e.value,
    };
    if (statusCode == 204) return const ThreeDsChallengeRefresh();
    if (statusCode != 200) {
      return ThreeDsChallengeRejected.fromStatus(statusCode);
    }
    String? single(String name) {
      final values = h[name];
      if (values == null || values.length != 1) return null;
      final value = values.single.trim();
      return value.isEmpty ? null : value;
    }

    const invalid = ThreeDsChallengeRejected(ThreeDsRejection.unverifiable);
    final contentType = single('content-type');
    if (contentType == null) return invalid;
    final parts = contentType.split(';').map((p) => p.trim()).toList();
    if (parts.first.toLowerCase() != 'text/html') return invalid;
    for (final parameter in parts.skip(1)) {
      final pair = parameter.split('=');
      if (pair.length != 2 ||
          pair[0].trim().toLowerCase() != 'charset' ||
          pair[1].trim().replaceAll('"', '').toLowerCase() != 'utf-8') {
        return invalid;
      }
    }
    final cacheControl = single('cache-control');
    if (cacheControl == null ||
        !cacheControl
            .toLowerCase()
            .split(',')
            .map((d) => d.trim())
            .contains('no-store')) {
      return invalid;
    }
    if (single('referrer-policy')?.toLowerCase() != 'no-referrer' ||
        single('x-content-type-options')?.toLowerCase() != 'nosniff') {
      return invalid;
    }
    final csp = single('content-security-policy');
    if (csp == null || !_validCsp(csp)) return invalid;
    final rawExpiry = single('x-3ds-expires-at');
    final expiry = rawExpiry == null ? null : _parseAware(rawExpiry);
    if (expiry == null || !expiry.isAfter(now.toUtc())) {
      return const ThreeDsChallengeRejected(ThreeDsRejection.expired);
    }
    if (body.isEmpty || body.length > maxBodyBytes) return invalid;
    final String html;
    try {
      html = const Utf8Decoder(allowMalformed: false).convert(body);
    } on FormatException {
      return invalid;
    }
    if (!_iframeTargetsChallengeHost(html)) return invalid;
    return ThreeDsChallengePage(
      html: html,
      expiresAt: expiry,
      protectionHeaders: {
        for (final name in _forwarded) name: single(name)!,
      },
    );
  }

  /// CSP: `frame-src` limitado al origen exacto de Mercado Pago México y
  /// `default-src`, `frame-ancestors`, `base-uri` y `form-action` en `'none'`.
  static bool _validCsp(String csp) {
    final directives = <String, String>{};
    for (final raw in csp.split(';')) {
      final directive = raw.trim();
      if (directive.isEmpty) continue;
      final tokens = directive.split(RegExp(r'\s+'));
      final name = tokens.first.toLowerCase();
      if (directives.containsKey(name)) return false;
      directives[name] = tokens.skip(1).join(' ');
    }
    return directives['default-src'] == "'none'" &&
        directives['frame-src'] == 'https://$challengeHost' &&
        directives['frame-ancestors'] == "'none'" &&
        directives['base-uri'] == "'none'" &&
        directives['form-action'] == "'none'";
  }

  /// Defensa adicional: el documento contiene exactamente un iframe cuyo
  /// `src` apunta al origen HTTPS de Mercado Pago México. No hay scripts.
  static bool _iframeTargetsChallengeHost(String html) {
    final lower = html.toLowerCase();
    if (lower.contains('<script') ||
        RegExp('<iframe').allMatches(lower).length != 1) {
      return false;
    }
    final src = RegExp(r'''<iframe[^>]*\ssrc="([^"]+)"''').firstMatch(html);
    if (src == null) return false;
    final url = Uri.tryParse(
      src
          .group(1)!
          .replaceAll('&quot;', '"')
          .replaceAll('&#x27;', "'")
          .replaceAll('&amp;', '&'),
    );
    return url != null &&
        url.scheme == 'https' &&
        url.host == challengeHost &&
        !url.hasPort &&
        url.userInfo.isEmpty &&
        !url.hasFragment;
  }

  /// ISO 8601 con zona horaria explícita (equivalente a `AwareDatetime`).
  static DateTime? _parseAware(String raw) {
    if (!RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(raw)) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }
}

/// HTTP 204: el desafío ya no aplica. Releer el pago; nunca decodificar JSON.
final class ThreeDsChallengeRefresh extends ThreeDsChallengeResult {
  const ThreeDsChallengeRefresh();
}

enum ThreeDsRejection {
  /// 401: renovar la sesión en la misma cuenta.
  unauthorized,

  /// 403/404: no continuar con esta referencia.
  forbidden,

  /// 409: releer el estado antes de decidir.
  conflict,

  /// 422: parámetros o encabezados inválidos.
  invalidRequest,

  /// 429: respetar la espera progresiva.
  rateLimited,

  /// 503: autenticación no habilitada o no verificable.
  unavailable,

  /// 500, código desconocido o respuesta sin protecciones.
  unverifiable,

  /// Vigencia ausente o vencida.
  expired,
}

/// Cualquier otra respuesta: se trata como error, se conserva el UUID y el
/// pago permanece pendiente de consulta. Nunca se renderiza.
final class ThreeDsChallengeRejected extends ThreeDsChallengeResult {
  const ThreeDsChallengeRejected(this.reason, {this.statusCode});

  factory ThreeDsChallengeRejected.fromStatus(int statusCode) =>
      ThreeDsChallengeRejected(
        switch (statusCode) {
          401 => ThreeDsRejection.unauthorized,
          403 || 404 => ThreeDsRejection.forbidden,
          409 => ThreeDsRejection.conflict,
          422 => ThreeDsRejection.invalidRequest,
          429 => ThreeDsRejection.rateLimited,
          503 => ThreeDsRejection.unavailable,
          _ => ThreeDsRejection.unverifiable,
        },
        statusCode: statusCode,
      );

  final ThreeDsRejection reason;
  final int? statusCode;
}

/// Resultado de la vista nativa. Ninguno acredita el pago: todos conducen a
/// una consulta con el UUID original.
enum ThreeDsViewOutcome {
  /// El usuario cerró o volvió. Solo inicia una consulta.
  closed('closed'),

  /// Se alcanzó `X-3DS-Expires-At`. No equivale a rechazo.
  expired('expired'),

  /// La vista no pudo garantizar sus controles o falló la carga.
  failed('failed'),

  /// La plataforma no admite la vista segura.
  unsupported('unsupported');

  const ThreeDsViewOutcome(this.wireValue);
  final String wireValue;

  static ThreeDsViewOutcome fromWire(String? raw) => values.firstWhere(
        (v) => v.wireValue == raw,
        orElse: () => ThreeDsViewOutcome.failed,
      );
}
