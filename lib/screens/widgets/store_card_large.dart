import 'package:flutter/material.dart';
import '../../models/home_store.dart';

class StoreCardLarge extends StatelessWidget {
  final HomeStore store;
  final VoidCallback onTap;

  const StoreCardLarge({
    super.key,
    required this.store,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: const BoxDecoration(
                color: Color(0xFFFFF1E5),
                borderRadius: BorderRadius.horizontal(
                  right: Radius.circular(16),
                ),
              ),
              child: Center(
                child: store.emoji.isNotEmpty
                    ? Text(store.emoji, style: const TextStyle(fontSize: 40))
                    : Icon(store.icon,
                        size: 46, color: const Color(0xFFFF6B00)),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      store.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (store.hasRating) ...[
                          const Icon(Icons.star,
                              size: 16, color: Color(0xFFFFB300)),
                          const SizedBox(width: 4),
                          Text(store.ratingText,
                              style: const TextStyle(fontSize: 13)),
                        ] else
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF1E5),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'جديد',
                              style: TextStyle(
                                fontSize: 11,
                                color: Color(0xFFFF6B00),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        if (store.deliveryTime.isNotEmpty) ...[
                          const SizedBox(width: 12),
                          const Icon(Icons.access_time,
                              size: 15, color: Colors.grey),
                          const SizedBox(width: 4),
                          Text(store.deliveryTime,
                              style: const TextStyle(
                                  fontSize: 13, color: Colors.grey)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.delivery_dining,
                            size: 16, color: Color(0xFFFF6B00)),
                        const SizedBox(width: 4),
                        Text(
                          'توصيل: ${store.deliveryFee.toStringAsFixed(0)} ج.م',
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFFFF6B00),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
