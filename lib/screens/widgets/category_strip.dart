import 'package:flutter/material.dart';
import '../../models/home_store.dart';
import 'category_card.dart';

class CategoryStrip extends StatelessWidget {
  final List<HomeCategory> categories;
  final String? selectedKey;
  final ValueChanged<String> onSelect;

  const CategoryStrip({
    super.key,
    required this.categories,
    required this.selectedKey,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        itemCount: categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final cat = categories[i];
          final selected = cat.key == selectedKey;
          return CategoryCard(
            category: cat,
            selected: selected,
            onTap: () => onSelect(selected ? '' : cat.key),
          );
        },
      ),
    );
  }
}
