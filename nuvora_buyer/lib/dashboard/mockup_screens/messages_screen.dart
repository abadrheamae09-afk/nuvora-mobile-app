// ============================================================
// messages_screen.dart
// The buyer's inbox — one row per store.
//
// Reads GET /api/buyer/messages, which is the website's own
// `conversations` table for the signed-in buyer: the same threads
// the seller answers in Seller Centre → Messages and the buyer
// reads on /messages. Tapping a row opens that store's thread,
// the same one "Contact Seller" and "Chat now" open.
// ============================================================

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/api/buyer_api.dart';
import '../../core/navigation/buyer_nav_bar.dart';

class MockupMessagesScreen extends StatefulWidget {
  const MockupMessagesScreen({super.key});

  @override
  State<MockupMessagesScreen> createState() => _MockupMessagesScreenState();
}

class _MockupMessagesScreenState extends State<MockupMessagesScreen> {
  static const _surface = Color(0xFFFCF9F8);
  static const _forest = Color(0xFF173628);
  static const _forestDeep = Color(0xFF012114);
  static const _secondary = Color(0xFF44664B);
  static const _sage = Color(0xFFE8F0EA);
  static const _lowSurface = Color(0xFFF6F3F2);
  static const _outline = Color(0xFF727973);
  static const _ink = Color(0xFF1C1B1B);
  static const _danger = Color(0xFFBA1A1A);

  List<Map<String, dynamic>> _conversations = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  int _toInt(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}'.trim()) ?? 0;
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final data = await BuyerApi.instance.chatInbox();
      final rows = data['conversations'];

      if (!mounted) return;
      setState(() {
        _conversations = [
          for (final row in (rows is List ? rows : const []))
            if (row is Map) Map<String, dynamic>.from(row),
        ];
        _loading = false;
      });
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
        _error = 'Could not load your messages. Check your connection.';
      });
    }
  }

  Future<void> _openThread(Map<String, dynamic> row) async {
    final conversationId = _toInt(row['id']);
    final sellerId = _toInt(row['seller_id']);
    if (conversationId <= 0 || sellerId <= 0) return;

    await Navigator.of(context).push(
      buyerChatRoute(
        conversationId: conversationId,
        sellerId: sellerId,
        storeName: (row['store_name'] ?? 'Store').toString(),
      ),
    );

    if (!mounted) return;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: _surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: _forest,
        title: Text(
          'Messages',
          style: GoogleFonts.playfairDisplay(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: _forest,
          ),
        ),
      ),
      body: _buildBody(),
      bottomNavigationBar: const BuyerNavBar(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: _forest));
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 40, color: _secondary),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: _outline,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }

    if (_conversations.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 16, 28, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: const BoxDecoration(
                  color: _sage,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.chat_bubble_outline_rounded,
                  size: 36,
                  color: _secondary,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'No messages yet',
                textAlign: TextAlign.center,
                style: GoogleFonts.playfairDisplay(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: _forest,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Open a store and tap Chat now, or use Contact Seller on an '
                'order. Your conversation with that store appears here.',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  height: 1.5,
                  color: _outline,
                ),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _forest,
                  side: const BorderSide(color: Color(0xFFC1C8C2)),
                  shape: const StadiumBorder(),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                ),
                icon: const Icon(Icons.storefront_outlined, size: 18),
                label: const Text('Browse products'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: _forest,
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 18),
        itemCount: _conversations.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, i) => _buildRow(_conversations[i]),
      ),
    );
  }

  Widget _buildRow(Map<String, dynamic> row) {
    final name = (row['store_name'] ?? 'NUVORA Store').toString();
    final preview = (row['preview'] ?? '').toString();
    final time = (row['time'] ?? '').toString();
    final unread = _toInt(row['unread']);
    final blocked = row['blocked'] == true;
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => word[0].toUpperCase())
        .join();

    return InkWell(
      onTap: () => _openThread(row),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: unread > 0
                ? _sage
                : const Color(0x14173628),
            width: unread > 0 ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _lowSurface,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0x14173628)),
              ),
              child: Text(
                initials.isEmpty ? 'N' : initials,
                style: GoogleFonts.playfairDisplay(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: _forestDeep,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight:
                                unread > 0 ? FontWeight.w800 : FontWeight.w600,
                            color: _ink,
                          ),
                        ),
                      ),
                      if (time.isNotEmpty)
                        Text(
                          time,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10.5,
                            color: _outline,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (blocked) ...[
                        const Icon(Icons.block_rounded,
                            size: 13, color: _danger),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            color: unread > 0 ? _forestDeep : _outline,
                            fontWeight:
                                unread > 0 ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ),
                      if (unread > 0) ...[
                        const SizedBox(width: 8),
                        Container(
                          constraints: const BoxConstraints(minWidth: 18),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: _secondary,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            unread > 99 ? '99+' : '$unread',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
