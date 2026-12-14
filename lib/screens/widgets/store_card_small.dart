import 'package:flutter/material.dart';
import '../../models/home_store.dart';
import '../../theme.dart';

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
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Container(
          width: 180,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: AppElevation.cardBorder,
            boxShadow: AppElevation.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 101,
                decoration: const BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(AppRadius.card),
                  ),
                ),
                child: Center(
                  child: store.emoji.isNotEmpty
                      ? Text(store.emoji, style: const TextStyle(fontSize: 34))
                      : Icon(store.icon, size: 38, color: AppColors.primary),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpace.x3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      store.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.itemTitle.copyWith(fontSize: 16),
                    ),
                    const SizedBox(height: AppSpace.x2),
                    Row(
                      children: [
                        if (store.hasRating) ...[
                          const Icon(Icons.star_rounded,
                              size: 14, color: Color(0xFFB45309)),
                          const SizedBox(width: 2),
                          Text(store.ratingText, style: AppText.captionStrong),
                        ] else
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: AppSpace.x2, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                            ),
                            child: const Text(
                              'جديد',
                              style: TextStyle(
                                fontSize: 11,
                                height: 1.4,
                                color: AppColors.primaryInk,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        const Spacer(),
                        if (store.deliveryTime.isNotEmpty) ...[
                          const Icon(Icons.schedule,
                              size: 12, color: AppColors.textMuted),
                          const SizedBox(width: 2),
                          Text(store.deliveryTime, style: AppText.caption),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.delivery_dining,
                            size: 14, color: AppColors.textMuted),
                        const SizedBox(width: 4),
                        Text('توصيل',
                            style: AppText.caption.copyWith(fontSize: 11)),
                        const SizedBox(width: 4),
                        Text(
                          '${store.deliveryFee.toStringAsFixed(0)} ج.م',
                          style: AppText.captionStrong,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
