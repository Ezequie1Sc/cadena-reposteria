import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../app/theme/v5_design_system.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../shared/widgets/commerce/app_commerce_widgets.dart';
import '../../../../shared/widgets/feedback/app_states.dart';
import '../../../../shared/widgets/feedback/app_toast.dart';
import '../../../../shared/widgets/images/app_images.dart';
import '../../../../shared/widgets/loading/app_skeletons.dart';
import '../../data/export/ticket_image_exporter.dart';
import '../../domain/entities/order_tracking.dart';
import '../providers/orders_provider.dart';
import '../widgets/orders_ui.dart';

class TicketScreen extends ConsumerStatefulWidget {
  const TicketScreen({super.key, required this.ticketId, this.exporter});
  final int ticketId;
  final TicketImageExporter? exporter;

  @override
  ConsumerState<TicketScreen> createState() => _TicketScreenState();
}

enum _ExportAction { download, share }

class _TicketScreenState extends ConsumerState<TicketScreen> {
  final _receiptKey = GlobalKey();
  _ExportAction? _busy;

  TicketImageExporter get _exporter =>
      widget.exporter ?? const TicketImageExporter();

  Future<void> _export(TicketRecord ticket, _ExportAction action) async {
    if (_busy != null) return;
    setState(() => _busy = action);
    final name = TicketImageExporter.fileNameFor(ticket.ticketNumber);
    var saved = false;
    String? savedUri;
    try {
      final bytes = await _exporter.capture(_receiptKey);
      if (action == _ExportAction.download) {
        savedUri = await _exporter.save(bytes, name);
        saved = true;
      } else {
        await _exporter.share(bytes, name);
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      AppToast.error(
        context,
        action == _ExportAction.download
            ? 'No se pudo guardar el ticket'
            : 'No se pudo compartir el ticket',
        e.code == 'denied'
            ? 'Permite el acceso a tus fotos para guardarlo.'
            : 'Inténtalo de nuevo.',
      );
    } catch (_) {
      if (!mounted) return;
      AppToast.error(
        context,
        action == _ExportAction.download
            ? 'No se pudo guardar el ticket'
            : 'No se pudo compartir el ticket',
        'Inténtalo de nuevo.',
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
    // La confirmación solo aparece si el archivo se guardó correctamente.
    if (saved && mounted) {
      await TicketDownloadedSheet.show(
        context,
        fileName: name,
        onOpen: savedUri == null ? null : () => _exporter.open(savedUri!),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(ticketDetailProvider(widget.ticketId));
    return Scaffold(
      backgroundColor: OrderColors.background(context),
      appBar: const OrdersTopBar(title: 'Ticket comercial'),
      body: async.when(
        loading: () => const _TicketSkeleton(),
        error: (err, _) => AppErrorView(
          message: AppErrorView.describe(err),
          onRetry: () => ref.invalidate(ticketDetailProvider(widget.ticketId)),
        ),
        data: (ticket) => SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  V5Spacing.lg,
                  V5Spacing.xs,
                  V5Spacing.lg,
                  V5Spacing.xl,
                ),
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: RepaintBoundary(
                        key: _receiptKey,
                        child: CommercialReceipt(ticket: ticket),
                      ),
                    ),
                  ),
                  const SizedBox(height: V5Spacing.lg),
                  _ReceiptButton(
                    filled: true,
                    icon: LucideIcons.download,
                    label: 'Descargar ticket',
                    loading: _busy == _ExportAction.download,
                    onPressed: _busy == null
                        ? () => _export(ticket, _ExportAction.download)
                        : null,
                  ),
                  const SizedBox(height: V5Spacing.md),
                  _ReceiptButton(
                    filled: false,
                    icon: LucideIcons.share2,
                    label: 'Compartir ticket',
                    loading: _busy == _ExportAction.share,
                    onPressed: _busy == null
                        ? () => _export(ticket, _ExportAction.share)
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Recibo digital: siempre blanco con texto oscuro, también en modo oscuro,
/// para que el PNG exportado conserve el mismo aspecto.
class CommercialReceipt extends StatelessWidget {
  const CommercialReceipt({super.key, required this.ticket});

  final TicketRecord ticket;

  static const _ink = Color(0xFF1B1B1F);
  static const _muted = Color(0xFF7A7377);

  @override
  Widget build(BuildContext context) {
    final issued = ticket.issuedAt.toLocal();
    final rows = <(String, String)>[
      ('Folio', ticket.ticketNumber),
      ('Fecha', DateFormat('d MMM yyyy', 'es_MX').format(issued)),
      ('Hora', DateFormat('HH:mm', 'es_MX').format(issued)),
      if (ticket.paymentMethodName != null)
        ('Método de pago', ticket.paymentMethodName!),
      if (ticket.productCount > 0) ('Productos', '${ticket.productCount}'),
    ];
    const label = TextStyle(color: _muted, fontSize: 13);
    const value = TextStyle(
      color: _ink,
      fontSize: 13,
      fontWeight: FontWeight.w700,
    );

    return Theme(
      data: Theme.of(context).copyWith(brightness: Brightness.light),
      child: ColoredBox(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
          child: Column(
            children: [
              const AppSvgAsset(
                AppAssets.logoFull,
                height: 64,
                semanticsLabel: 'DulceGestión',
              ),
              if (ticket.branchName.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  ticket.branchName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ],
              const SizedBox(height: 18),
              const DashedDivider(),
              const SizedBox(height: 22),
              _PaymentBadge(paid: ticket.paid),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: PriceText(
                  money: ticket.total,
                  style: const TextStyle(
                    color: V5Colors.burgundy,
                    fontSize: 40,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                  currencyStyle: const TextStyle(
                    color: _muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const DashedDivider(),
              const SizedBox(height: 8),
              for (final (k, v) in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(k, style: label),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          v,
                          textAlign: TextAlign.right,
                          style: value,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              const DashedDivider(),
              const SizedBox(height: 18),
              const Text(
                '¡Gracias por tu compra!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: V5Colors.burgundy,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (ticket.notice.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  ticket.notice,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PaymentBadge extends StatelessWidget {
  const _PaymentBadge({required this.paid});

  final bool paid;

  @override
  Widget build(BuildContext context) {
    // Solo se confirma el pago si el backend lo reporta como pagado.
    final color = paid ? OrderColors.success : OrderColors.warning;
    final disc = Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Icon(
        paid ? LucideIcons.check : LucideIcons.clock,
        color: Colors.white,
        size: 28,
      ),
    );
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: paid ? 'Pago confirmado' : 'Pago pendiente de confirmación',
      excludeSemantics: true,
      child: Column(
        children: [
          if (reduce || !paid)
            disc
          else
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.4, end: 1),
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOutBack,
              builder: (_, v, child) => Opacity(
                opacity: v.clamp(0, 1),
                child: Transform.scale(scale: v, child: child),
              ),
              child: disc,
            ),
          const SizedBox(height: 10),
          Text(
            paid ? 'Pago confirmado' : 'Pago pendiente de confirmación',
            style: TextStyle(
              color: color,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptButton extends StatelessWidget {
  const _ReceiptButton({
    required this.filled,
    required this.icon,
    required this.label,
    required this.loading,
    required this.onPressed,
  });

  final bool filled;
  final IconData icon;
  final String label;
  final bool loading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final accent = OrderColors.accent(context);
    final fg = filled ? Colors.white : accent;
    final child = loading
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: fg),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: filled ? BorderSide.none : BorderSide(color: accent, width: 1.2),
    );
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: filled
            ? (onPressed == null && !loading
                ? V5Colors.burgundy.withValues(alpha: 0.4)
                : V5Colors.burgundy)
            : Colors.transparent,
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: onPressed,
          child: SizedBox(height: 54, child: Center(child: child)),
        ),
      ),
    );
  }
}

class _TicketSkeleton extends StatelessWidget {
  const _TicketSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(V5Spacing.lg),
      children: const [
        OrderSurface(
          child: Column(
            children: [
              ShimmerBox(width: 120, height: 48),
              SizedBox(height: 24),
              ShimmerBox(
                width: 56,
                height: 56,
                borderRadius: BorderRadius.all(Radius.circular(28)),
              ),
              SizedBox(height: 14),
              ShimmerBox(width: 200, height: 36),
              SizedBox(height: 24),
              ShimmerBox(width: double.infinity, height: 14),
              SizedBox(height: 12),
              ShimmerBox(width: double.infinity, height: 14),
              SizedBox(height: 12),
              ShimmerBox(width: double.infinity, height: 14),
              SizedBox(height: 12),
              ShimmerBox(width: double.infinity, height: 14),
            ],
          ),
        ),
        SizedBox(height: V5Spacing.lg),
        ShimmerBox(
          width: double.infinity,
          height: 54,
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ],
    );
  }
}

/// Confirmación de descarga: no se cierra por tiempo, solo con «Listo».
class TicketDownloadedSheet extends StatelessWidget {
  const TicketDownloadedSheet({
    super.key,
    required this.fileName,
    required this.onOpen,
  });

  final String fileName;

  /// `null` si el sistema no devolvió una URI para abrir la imagen.
  final Future<void> Function()? onOpen;

  static Future<void> show(
    BuildContext context, {
    required String fileName,
    required Future<void> Function()? onOpen,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: Duration(milliseconds: 320),
              reverseDuration: Duration(milliseconds: 200),
            ),
      builder: (_) => TicketDownloadedSheet(fileName: fileName, onOpen: onOpen),
    );
  }

  Future<void> _open(BuildContext context) async {
    try {
      await onOpen!();
    } on PlatformException catch (e) {
      if (!context.mounted) return;
      AppToast.warning(
        context,
        e.code == 'no_app'
            ? 'No hay una app para abrir imágenes'
            : 'No se pudo abrir la imagen',
        'Tu ticket sigue guardado en Imágenes › DulceGestion.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF1B1B1F);
    const muted = Color(0xFF7A7377);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final check = Container(
      width: 60,
      height: 60,
      decoration: const BoxDecoration(
        color: OrderColors.success,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: const Icon(LucideIcons.check, color: Colors.white, size: 30),
    );
    final display = fileName.endsWith('.png')
        ? fileName.substring(0, fileName.length - 4)
        : fileName;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: reduce
                  ? check
                  : TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.5, end: 1),
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeOutBack,
                      builder: (_, v, child) =>
                          Transform.scale(scale: v, child: child),
                      child: check,
                    ),
            ),
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: const Text(
                '¡Ticket descargado!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Tu comprobante se ha guardado correctamente.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 13.5),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: V5Colors.homeCream,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.image,
                    size: 20,
                    color: V5Colors.burgundy,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          display,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Text(
                          'Imagen PNG',
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    LucideIcons.circleCheck,
                    size: 18,
                    color: OrderColors.success,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (onOpen != null) ...[
              Material(
                color: V5Colors.burgundy,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => _open(context),
                  child: const SizedBox(
                    height: 54,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          LucideIcons.imageUp,
                          size: 18,
                          color: Colors.white,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Abrir imagen',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(
                foregroundColor: V5Colors.burgundy,
                minimumSize: const Size.fromHeight(54),
                side: const BorderSide(color: V5Colors.burgundy, width: 1.2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Listo'),
            ),
          ],
        ),
      ),
    );
  }
}
