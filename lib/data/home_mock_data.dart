import 'package:flutter/material.dart';
import '../models/home_store.dart';

/// أقسام الرئيسية. المتاجر نفسها بتيجي من جدول `stores` على Supabase.
const List<HomeCategory> kCategories = [
  HomeCategory(key: 'مطاعم', label: 'مطاعم', icon: Icons.restaurant),
  HomeCategory(key: 'برجر', label: 'برجر', icon: Icons.lunch_dining),
  HomeCategory(key: 'كافيه', label: 'كافيه', icon: Icons.local_cafe),
  HomeCategory(key: 'حلويات', label: 'حلويات', icon: Icons.cake),
  HomeCategory(key: 'مشويات', label: 'مشويات', icon: Icons.kebab_dining),
  HomeCategory(
      key: 'سوبر ماركت', label: 'سوبر ماركت', icon: Icons.shopping_cart),
  HomeCategory(
      key: 'صيدلية', label: 'صيدلية', icon: Icons.local_pharmacy),
];
