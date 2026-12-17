import 'package:flutter/material.dart';
import '../../models/home_store.dart';
import '../../theme.dart';

class StoreCardLarge extends StatelessWidget {
  final HomeStore store;
  final VoidCallback onTap;

  /// المسافة من العميل، بتتعرض بس في وضع «الأقرب ليّا».
  final double? distanceKm;

  const StoreCardLarge({
    super.key,
    required this.store,
    required this.onTap,
    this.distanceKm,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Container(
          margin: const EdgeInsets.only(bottom: AppSpace.cardGap),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: AppElevation.cardBorder,
            boxShadow: AppElevation.card,
          ),
          child: Row(
            children: [
              Container(
                width: 104,
                height: 104,
                decoration: const BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: BorderRadius.horizontal(
                    right: Radius.circular(AppRadius.card),
                  ),
                ),
                child: Center(
                  child: store.emoji.isNotEmpty
                      ? Text(store.emoji, style: const TextStyle(fontSize: 40))
                      : Icon(store.icon, size: 44, color: AppColors.primary),
                ),
              ),
              Expanded(
                child: Padding(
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
                                size: 16, color: Color(0xFFB45309)),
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
                          if (store.deliveryTime.isNotEmpty) ...[
                            const SizedBox(width: AppSpace.x3),
                            const Icon(Icons.schedule,
                                size: 14, color: AppColors.textMuted),
                            const SizedBox(width: 2),
                            Text(store.deliveryTime, style: AppText.caption),
                          ],
                          if (distanceKm != null) ...[
                            const SizedBox(width: AppSpace.x3),
                            const Icon(Icons.near_me,
                                size: 14, color: AppColors.primaryInk),
                            const SizedBox(width: 2),
                            Text(
                              distanceLabel(distanceKm!),
                              style: AppText.captionStrong
                                  .copyWith(color: AppColors.primaryInk),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.delivery_dining,
                              size: 16, color: AppColors.textMuted),
                          const SizedBox(width: 4),
                          Text('توصيل: ', style: AppText.caption),
                          Text(
                            '${store.deliveryFee.toStringAsFixed(0)} ج.م',
                            style: AppText.captionStrong,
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
      ),
    );
  }
}
