import 'dart:math';

import '../models/wardrobe_item.dart';

enum OutfitComposition { separates, onePiece }

class WardrobeOutfit {
  const WardrobeOutfit({required this.items, required this.missingCategories});

  final List<WardrobeItem> items;
  final List<WardrobeCategory> missingCategories;

  bool get isComplete => missingCategories.isEmpty;
}

WardrobeOutfit generateWardrobeOutfit({
  required List<WardrobeItem> items,
  required OutfitComposition composition,
  bool includeOuterwear = false,
  bool includeAccessories = false,
  Random? random,
}) {
  final rng = random ?? Random();
  final requiredCategories = composition == OutfitComposition.separates
      ? const [
          WardrobeCategory.upper,
          WardrobeCategory.lower,
          WardrobeCategory.footwear,
        ]
      : const [WardrobeCategory.onePiece, WardrobeCategory.footwear];
  final selected = <WardrobeItem>[];
  final missing = <WardrobeCategory>[];

  for (final category in requiredCategories) {
    final candidates = items.where((item) => item.category == category).toList();
    if (candidates.isEmpty) {
      missing.add(category);
    } else {
      selected.add(candidates[rng.nextInt(candidates.length)]);
    }
  }

  for (final option in [
    if (includeOuterwear) WardrobeCategory.outerwear,
    if (includeAccessories) WardrobeCategory.accessory,
  ]) {
    final candidates = items.where((item) => item.category == option).toList();
    if (candidates.isNotEmpty) {
      selected.add(candidates[rng.nextInt(candidates.length)]);
    }
  }

  return WardrobeOutfit(
    items: List.unmodifiable(selected),
    missingCategories: List.unmodifiable(missing),
  );
}
