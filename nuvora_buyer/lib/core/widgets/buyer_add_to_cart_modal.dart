// ============================================================
// buyer_add_to_cart_modal.dart
// The ONE "Added to cart" success modal for every buyer screen.
//
// Rules it enforces (so a success message can never get stuck or
// stack on top of the buyer's next page):
//   • shown once per successful add — a second add while it is open
//     only refreshes the text and restarts the 2 s timer;
//   • closes by itself after ~2 s;
//   • closes with the × button, a tap on the dimmed background, the
//     system back button and the Escape key;
//   • "View cart" closes it first, then opens the cart page;
//   • it is a route of its own, so leaving the page removes it.
//
// It is announced to screen readers and every action is a real
// button with a label and a visible focus ring.
// ============================================================

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

class BuyerAddToCartModal {
  BuyerAddToCartModal._();

  /// How long the success modal stays on screen.
  static const Duration autoCloseAfter = Duration(seconds: 2);

  static _ModalSession? _session;

  /// True while a success modal is on screen.
  static bool get isVisible => _session?.isOpen ?? false;

  /// Shows the success modal, or refreshes the one already on screen.
  ///
  /// [onViewCart] runs only when the buyer chooses "View cart"; the modal is
  /// already closed by then.
  static Future<void> show(
    BuildContext context, {
    required String productName,
    int? cartCount,
    VoidCallback? onViewCart,
  }) async {
    final open = _session;
    if (open != null && open.isOpen) {
      // Adding another item while the modal is open must not stack a
      // second copy: update the message and restart the auto-close timer.
      open.update(
        productName: productName,
        cartCount: cartCount,
        onViewCart: onViewCart,
      );
      return;
    }

    final session = _ModalSession(
      productName: productName,
      cartCount: cartCount,
      onViewCart: onViewCart,
    );
    _session = session;

    try {
      await showDialog<void>(
        context: context,
        useRootNavigator: true,
        barrierDismissible: true,
        barrierLabel: 'Close the added to cart message',
        builder: (_) => _AddToCartDialog(session: session),
      );
    } finally {
      session.isOpen = false;
      session.dispose();
      if (identical(_session, session)) _session = null;
    }
  }
}

/// Everything the dialog draws. Mutable so a second add can refresh the
/// visible message without opening another dialog.
class _ModalSession extends ChangeNotifier {
  _ModalSession({
    required this.productName,
    this.cartCount,
    this.onViewCart,
  });

  String productName;
  int? cartCount;
  VoidCallback? onViewCart;
  bool isOpen = true;

  void update({
    required String productName,
    int? cartCount,
    VoidCallback? onViewCart,
  }) {
    this.productName = productName;
    this.cartCount = cartCount;
    this.onViewCart = onViewCart;
    notifyListeners();
  }
}

class _AddToCartDialog extends StatefulWidget {
  const _AddToCartDialog({required this.session});

  final _ModalSession session;

  @override
  State<_AddToCartDialog> createState() => _AddToCartDialogState();
}

class _AddToCartDialogState extends State<_AddToCartDialog> {
  static const Color _forest = Color(0xFF173628);
  static const Color _deepPine = Color(0xFF012114);
  static const Color _sage = Color(0xFFC2E9C7);
  static const Color _sageText = Color(0xFF2C4E35);
  static const Color _outline = Color(0xFF727973);
  static const Color _surface = Color(0xFFFCF9F8);

  Timer? _timer;
  bool _closing = false;
  bool _cartRequested = false;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_restartTimer);
    _restartTimer();

    // Announce once, after the first frame so the view exists.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      SemanticsService.sendAnnouncement(
        View.of(context),
        'Added to cart',
        TextDirection.ltr,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    // The dialog is gone (closed, or its route was removed by the buyer
    // navigating): its state must never be reused by a later add.
    widget.session.isOpen = false;
    widget.session.removeListener(_restartTimer);
    super.dispose();
  }

  /// Restarts the 2 s auto-close and redraws the new message.
  void _restartTimer() {
    _timer?.cancel();
    _timer = Timer(BuyerAddToCartModal.autoCloseAfter, _close);
    if (mounted) setState(() {});
  }

  void _close() {
    if (_closing || !mounted) return;
    _closing = true;
    _timer?.cancel();
    Navigator.of(context).pop();
  }

  void _viewCart() {
    if (_closing) return;
    _cartRequested = true;
    _close();

    // Let the dialog finish closing before the page underneath changes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_cartRequested) return;
      _cartRequested = false;
      widget.session.onViewCart?.call();
    });
  }

  TextStyle _serif(double size) => GoogleFonts.playfairDisplay(
        fontSize: size,
        fontWeight: FontWeight.w600,
        color: _deepPine,
        height: 1.25,
      );

  TextStyle _sans(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = const Color(0xFF424844),
    double? height,
  }) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
      );

  @override
  Widget build(BuildContext context) {
    final count = widget.session.cartCount;
    final name = widget.session.productName.trim();

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): _close,
      },
      child: Focus(
        autofocus: true,
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Semantics(
              container: true,
              liveRegion: true,
              label: [
                'Added to cart.',
                if (name.isNotEmpty) name,
                if (count != null && count > 0)
                  '$count ${count == 1 ? 'item' : 'items'} in your cart.',
              ].join(' '),
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: _forest.withValues(alpha: 0.08),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33173628),
                      blurRadius: 28,
                      spreadRadius: -4,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: const BoxDecoration(
                            color: _sage,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            size: 26,
                            color: _sageText,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Added to cart', style: _serif(19)),
                                const SizedBox(height: 3),
                                Text(
                                  name.isEmpty
                                      ? 'Your item is saved in your cart.'
                                      : name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: _sans(12, height: 1.4),
                                ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: _close,
                          iconSize: 18,
                          visualDensity: VisualDensity.compact,
                          color: _outline,
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xFFF0EDED),
                            minimumSize: const Size(36, 36),
                            padding: EdgeInsets.zero,
                          ),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    if (count != null && count > 0) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Icon(Icons.shopping_bag_outlined,
                              size: 15, color: _sageText),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '$count ${count == 1 ? 'item' : 'items'} in '
                              'your cart',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _sans(
                                11.5,
                                weight: FontWeight.w600,
                                color: _sageText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _viewCart,
                        style: FilledButton.styleFrom(
                          backgroundColor: _forest,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(46),
                          textStyle: _sans(
                            13.5,
                            weight: FontWeight.w600,
                            color: Colors.white,
                          ),
                          shape: const StadiumBorder(),
                        ),
                        child: const Text('View cart'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Center(
                      child: TextButton(
                        onPressed: _close,
                        style: TextButton.styleFrom(
                          foregroundColor: _outline,
                          minimumSize: const Size(0, 36),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: _sans(12, weight: FontWeight.w600),
                        ),
                        child: const Text('Keep shopping'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
