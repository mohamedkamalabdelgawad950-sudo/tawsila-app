import 'package:flutter/material.dart';

class HomeStore {
  final String id;
  final String name;
  final String category;
  final double rating;
  final String deliveryTime;
  final double deliveryFee;
  final IconData icon;
  final List<String> productNames;

  const HomeStore({
    required this.id,
    required this.name,
    required this.category,
    required this.rating,
    required this.deliveryTime,
    required this.deliveryFee,
    required this.icon,
    this.productNames = const [],
  });
}

class HomeCategory {
  final String key;
  final String label;
  final IconData icon;

  const HomeCategory({
    required this.key,
    required this.label,
    required this.icon,
  });
}
