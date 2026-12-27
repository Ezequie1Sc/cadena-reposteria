import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart' show GlobalKey;
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// Exporta el ticket comercial como PNG de alta resolución.
///
/// Solo se captura el comprobante (el `RepaintBoundary` que lo envuelve), sin
/// botones, encabezado ni barra de estado.
class TicketImageExporter {
  const TicketImageExporter();

  static const double pixelRatio = 3.0;
  static const MethodChannel _channel =
      MethodChannel('dulcegestion/receipt_export');

  /// `DulceGestion_Ticket_{folio}.png`, con el folio saneado para que sea un
  /// nombre de archivo válido.
  static String fileNameFor(String folio) {
    final safe = folio.trim().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return 'DulceGestion_Ticket_${safe.isEmpty ? 'ticket' : safe}.png';
  }

  Future<Uint8List> capture(GlobalKey boundaryKey) async {
    final boundary = boundaryKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) {
      throw StateError('Ticket no disponible para exportar.');
    }
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('No se pudo generar la imagen.');
      return data.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  /// Guarda el PNG en la galería («Imágenes/DulceGestion») y devuelve la URI
  /// `content://` de MediaStore, si el sistema la proporciona.
  Future<String?> save(Uint8List bytes, String fileName) {
    return _channel.invokeMethod<String>('saveImage', {
      'bytes': bytes,
      'name': fileName,
    });
  }

  /// Abre la imagen guardada con el selector nativo de aplicaciones.
  /// Lanza `PlatformException(code: 'no_app')` si no hay una compatible.
  Future<void> open(String uri) async {
    await _channel.invokeMethod<bool>('openImage', uri);
  }

  /// Abre el selector nativo para compartir el PNG.
  Future<ShareResultStatus> share(Uint8List bytes, String fileName) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'image/png', name: fileName)],
        fileNameOverrides: [fileName],
      ),
    );
    return result.status;
  }
}
