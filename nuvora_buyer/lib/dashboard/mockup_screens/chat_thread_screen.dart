// ============================================================
// chat_thread_screen.dart
// One buyer ↔ store conversation.
//
// These are the website's own `conversations` / `conversation_messages`
// rows: the seller answers in Seller Centre → Messages, and the buyer
// sees the same thread here and on /messages. Nothing is duplicated.
//
// Opened by "Contact Seller" on an order, "Chat now" on a product or
// store, and from the Messages inbox. The buyer can attach a product
// they bought from this store — the backend only accepts a product the
// store actually sells, exactly like the website's product card.
// ============================================================

import 'package:flutter/material.dart';

import '../../core/api/buyer_api.dart';
import '../../core/navigation/buyer_nav_bar.dart';

// ── Design tokens (same palette as the other buyer screens) ──
class _C {
  static const surface = Color(0xFFFCF9F8);
  static const card = Colors.white;
  static const forest = Color(0xFF173628);
  static const forestDeep = Color(0xFF012114);
  static const secondary = Color(0xFF44664B);
  static const sage = Color(0xFFE8F0EA);
  static const lowSurface = Color(0xFFF6F3F2);
  static const outline = Color(0xFF727973);
  static const outlineSoft = Color(0xFFC1C8C2);
  static const ink = Color(0xFF1C1B1B);
  static const inkSoft = Color(0xFF424844);
  static const danger = Color(0xFFBA1A1A);
}

int _toInt(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}'.trim()) ?? 0;
}

class BuyerChatScreen extends StatefulWidget {
  const BuyerChatScreen({
    super.key,
    required this.conversationId,
    required this.sellerId,
    required this.storeName,
    this.attachProductId,
  });

  /// The `conversations.id` shared by the app and the website.
  final int conversationId;

  /// The store (`users.id` of the seller) this thread belongs to.
  final int sellerId;

  final String storeName;

  /// A product the buyer already bought from this store, pre-attached when
  /// the chat was opened from that order.
  final int? attachProductId;

  @override
  State<BuyerChatScreen> createState() => _BuyerChatScreenState();
}

class _BuyerChatScreenState extends State<BuyerChatScreen> {
  final _textCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  List<Map<String, dynamic>> _messages = const [];
  List<Map<String, dynamic>> _purchased = const [];

  int? _attachedId;
  String? _attachedName;

  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _attachedId = widget.attachProductId;
    _load();
    _loadPurchased();
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: _C.forest),
    );
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final data = await BuyerApi.instance
          .chatThread(widget.conversationId, read: true);
      final rows = data['messages'];

      if (!mounted) return;
      setState(() {
        _messages = [
          for (final row in (rows is List ? rows : const []))
            if (row is Map) Map<String, dynamic>.from(row),
        ];
        _loading = false;
        _error = null;
      });

      _scrollToBottom();
    } on BuyerApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.statusCode == 401
            ? 'Please sign in to see your messages.'
            : error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load this conversation. Check your connection.';
      });
    }
  }

  /// Every product this buyer bought from this store, newest order first —
  /// the only items the backend lets this thread attach.
  Future<void> _loadPurchased() async {
    try {
      final data = await BuyerApi.instance.orders();
      final rows = data['orders'];
      final products = <Map<String, dynamic>>[];
      final seen = <int>{};

      for (final row in (rows is List ? rows : const [])) {
        if (row is! Map) continue;
        if (_toInt(row['seller_id']) != widget.sellerId) continue;

        final items = row['items'];
        for (final item in (items is List ? items : const [])) {
          if (item is! Map) continue;
          final id = _toInt(item['product_id']);
          if (id <= 0 || !seen.add(id)) continue;

          products.add({
            'id': id,
            'name': (item['name'] ?? 'Product').toString(),
            'image': item['image'],
            'order': (row['order_number'] ?? '').toString(),
          });
        }
      }

      if (!mounted) return;
      setState(() {
        _purchased = products;
        if (_attachedId != null && _attachedName == null) {
          for (final product in products) {
            if (_toInt(product['id']) == _attachedId) {
              _attachedName = product['name'].toString();
              break;
            }
          }
        }
      });
    } catch (_) {
      // The conversation still works; only the attach list stays empty.
    }
  }

  Future<void> _pickPurchasedProduct() async {
    if (_purchased.isEmpty) {
      _snack('You have not bought anything from this store yet.');
      return;
    }

    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: _C.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Text(
                'Attach a product you bought',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _C.forestDeep,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(
                'The seller can see exactly which item you mean.',
                style: const TextStyle(fontSize: 12, color: _C.outline),
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                itemCount: _purchased.length,
                separatorBuilder: (_, _) => const SizedBox(height: 2),
                itemBuilder: (context, i) {
                  final product = _purchased[i];
                  return ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    leading: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _C.sage,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: (product['image'] ?? '').toString().isEmpty
                          ? const Icon(Icons.inventory_2_outlined,
                              size: 20, color: _C.secondary)
                          : Image.network(
                              product['image'].toString(),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Icon(
                                Icons.inventory_2_outlined,
                                size: 20,
                                color: _C.secondary,
                              ),
                            ),
                    ),
                    title: Text(
                      product['name'].toString(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _C.ink,
                      ),
                    ),
                    subtitle: Text(
                      'Order ${product['order']}',
                      style: const TextStyle(fontSize: 11, color: _C.outline),
                    ),
                    onTap: () => Navigator.pop(context, _toInt(product['id'])),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    if (picked == null || !mounted) return;
    setState(() {
      _attachedId = picked;
      _attachedName = _purchased
          .firstWhere(
            (product) => _toInt(product['id']) == picked,
            orElse: () => const {'name': 'Product'},
          )['name']
          .toString();
    });
  }

  Future<void> _send() async {
    final text = _textCtrl.text.trim();
    if (text.isEmpty && _attachedId == null) return;

    setState(() => _sending = true);

    try {
      await BuyerApi.instance.sendChatMessage(
        widget.conversationId,
        body: text,
        productId: _attachedId,
      );

      _textCtrl.clear();
      if (!mounted) return;
      setState(() {
        _attachedId = null;
        _attachedName = null;
      });
      await _load(quiet: true);
    } on BuyerApiException catch (error) {
      _snack(error.message);
    } catch (_) {
      _snack('Could not send your message.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _C.surface,
      appBar: AppBar(
        backgroundColor: _C.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: _C.forest,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.storeName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: _C.forestDeep,
              ),
            ),
            const Text(
              'Messages with this store',
              style: TextStyle(fontSize: 11, color: _C.outline),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(child: _buildBody()),
          _buildComposer(),
        ],
      ),
      bottomNavigationBar: const BuyerNavBar(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _C.forest));
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.forum_outlined, size: 40, color: _C.outline),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: _C.inkSoft),
              ),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: _load, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }

    if (_messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: _C.sage,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.chat_bubble_outline_rounded,
                    size: 30, color: _C.secondary),
              ),
              const SizedBox(height: 14),
              Text(
                'Say hello to ${widget.storeName}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _C.forestDeep,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Ask about an order, a size or a delivery. '
                'The store replies here and on the website.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: _C.outline, height: 1.5),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: _C.forest,
      onRefresh: () => _load(quiet: true),
      child: ListView.builder(
        controller: _scrollCtrl,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        itemCount: _messages.length,
        itemBuilder: (context, i) {
          final message = _messages[i];
          final previous = i == 0 ? null : _messages[i - 1];
          final showDate = previous == null ||
              previous['date']?.toString() != message['date']?.toString();

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showDate) _buildDateChip(message['date']),
              _buildBubble(message),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDateChip(dynamic date) {
    final label = (date ?? '').toString();
    if (label.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: _C.lowSurface,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            label,
            style: const TextStyle(fontSize: 10, color: _C.outline),
          ),
        ),
      ),
    );
  }

  Widget _buildBubble(Map<String, dynamic> message) {
    final mine = message['mine'] == true;
    final body = (message['body'] ?? '').toString().trim();
    final product = message['product'] is Map
        ? Map<String, dynamic>.from(message['product'] as Map)
        : null;
    final order = message['order'] is Map
        ? Map<String, dynamic>.from(message['order'] as Map)
        : null;
    final image = (message['image'] ?? '').toString();
    final time = (message['time'] ?? '').toString();
    final author = (message['author'] ?? '').toString();
    final isAuto = message['is_auto'] == true;

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
        decoration: BoxDecoration(
          color: mine ? _C.forest : _C.card,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(mine ? 14 : 4),
            bottomRight: Radius.circular(mine ? 4 : 14),
          ),
          border: mine ? null : Border.all(color: const Color(0x14173628)),
        ),
        child: Column(
          crossAxisAlignment:
              mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (!mine && (author.isNotEmpty || isAuto)) ...[
              Text(
                author.isNotEmpty ? author : widget.storeName,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: _C.secondary,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 3),
            ],
            if (image.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    image,
                    width: 190,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            if (product != null) _buildProductCard(product, mine),
            if (order != null) _buildOrderCard(order, mine),
            if (body.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  body,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.4,
                    color: mine ? Colors.white : _C.ink,
                  ),
                ),
              ),
            if (time.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  time,
                  style: TextStyle(
                    fontSize: 9.5,
                    color: mine ? Colors.white70 : _C.outline,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductCard(Map<String, dynamic> product, bool mine) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: mine ? Colors.white.withValues(alpha: 0.14) : _C.sage,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.inventory_2_outlined, size: 18, color: _C.secondary),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (product['name'] ?? 'Product').toString(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: mine ? Colors.white : _C.forestDeep,
                  ),
                ),
                if ((product['price'] ?? '').toString().isNotEmpty)
                  Text(
                    product['price'].toString(),
                    style: TextStyle(
                      fontSize: 11,
                      color: mine ? Colors.white70 : _C.secondary,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderCard(Map<String, dynamic> order, bool mine) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: mine ? Colors.white.withValues(alpha: 0.14) : _C.lowSurface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.receipt_long_outlined,
              size: 18, color: mine ? Colors.white : _C.secondary),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'Order ${(order['number'] ?? '').toString()} · '
              '${(order['total'] ?? '').toString()}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: mine ? Colors.white : _C.forestDeep,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComposer() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: const BoxDecoration(
          color: _C.surface,
          border: Border(top: BorderSide(color: Color(0x33C1C8C2))),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_attachedId != null)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _C.sage,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.inventory_2_outlined,
                        size: 16, color: _C.secondary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _attachedName ?? 'Product',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _C.forestDeep,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => setState(() {
                        _attachedId = null;
                        _attachedName = null;
                      }),
                      child: const Icon(Icons.close_rounded,
                          size: 16, color: _C.outline),
                    ),
                  ],
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  onPressed: _sending ? null : _pickPurchasedProduct,
                  tooltip: 'Attach a product you bought',
                  icon: const Icon(Icons.receipt_long_outlined,
                      color: _C.forest),
                ),
                Expanded(
                  child: TextField(
                    controller: _textCtrl,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      hintText: 'Message ${widget.storeName}…',
                      hintStyle:
                          const TextStyle(fontSize: 13, color: _C.outline),
                      filled: true,
                      fillColor: _C.lowSurface,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  onPressed: _sending ? null : _send,
                  tooltip: 'Send',
                  style: IconButton.styleFrom(
                    backgroundColor: _C.forest,
                    foregroundColor: Colors.white,
                  ),
                  icon: _sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_rounded, size: 18),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
