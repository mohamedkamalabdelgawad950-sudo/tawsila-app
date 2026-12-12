import 'package:flutter/material.dart';
import '../../models/home_store.dart';

class StoreCardSmall extends StatelessWidget {
  final HomeStore store;
  final VoidCallback onTap;

  const StoreCardSmall({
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
        width: 165,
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 80,
              decoration: const BoxDecoration(
                color: Color(0xFFFFF1E5),
                borderRadius:
                    BorderRadius.vertical(top: Radius.circular(16)),
              ),
              child: Center(
                child: store.emoji.isNotEmpty
                    ? Text(store.emoji, style: const TextStyle(fontSize: 34))
                    : Icon(store.icon,
                        size: 38, color: const Color(0xFFFF6B00)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    store.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      if (store.hasRating) ...[
                        const Icon(Icons.star,
                            size: 13, color: Color(0xFFFFB300)),
                        const SizedBox(width: 3),
                        Text(store.ratingText,
                            style: const TextStyle(fontSize: 11)),
                      ] else
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF1E5),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'جديد',
                            style: TextStyle(
                              fontSize: 10,
                              color: Color(0xFFFF6B00),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      const Spacer(),
                      if (store.deliveryTime.isNotEmpty) ...[
                        const Icon(Icons.access_time,
                            size: 12, color: Colors.grey),
                        const SizedBox(width: 3),
                        Text(store.deliveryTime,
                            style: const TextStyle(
                                fontSize: 11, color: Colors.grey)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      const Icon(Icons.delivery_dining,
                          size: 13, color: Color(0xFFFF6B00)),
                      const SizedBox(width: 3),
                      Text(
                        '${store.deliveryFee.toStringAsFixed(0)} ج.م',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFFFF6B00),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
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
