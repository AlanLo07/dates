import 'package:flutter/material.dart';

import '../../models/wardrobe_item.dart';
import '../../services/wardrobe_service.dart';
import '../../utils/colors.dart';
import '../../utils/wardrobe_outfit_generator.dart';
import 'wardrobe_photo.dart';

class WardrobeGeneratorScreen extends StatefulWidget {
  const WardrobeGeneratorScreen({super.key, required this.service});

  final WardrobeService service;

  @override
  State<WardrobeGeneratorScreen> createState() =>
      _WardrobeGeneratorScreenState();
}

class _WardrobeGeneratorScreenState extends State<WardrobeGeneratorScreen> {
  final Set<ClothingGender> _genders = ClothingGender.values.toSet();
  OutfitComposition _composition = OutfitComposition.separates;
  bool _includeOuterwear = false;
  bool _includeAccessories = false;
  bool _loading = false;
  String? _error;
  WardrobeOutfit? _outfit;

  Future<void> _generate() async {
    setState(() {
      _loading = true;
      _error = null;
      _outfit = null;
    });
    try {
      final items = <WardrobeItem>[];
      String? cursor;
      final seenCursors = <String>{};
      do {
        final page = await widget.service.list(
          clothingGenders: _genders.toList(),
          categories: WardrobeCategory.values,
          limit: 100,
          cursor: cursor,
        );
        items.addAll(page.items);
        cursor = page.nextCursor;
        if (cursor != null && !seenCursors.add(cursor)) {
          throw const FormatException('La paginacion del armario no avanzo.');
        }
      } while (cursor != null);

      final outfit = generateWardrobeOutfit(
        items: items,
        composition: _composition,
        includeOuterwear: _includeOuterwear,
        includeAccessories: _includeAccessories,
      );
      if (!mounted) return;
      setState(() {
        _outfit = outfit;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = wardrobeErrorMessage(error);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppBar(
      title: const Text('Generar conjunto'),
      backgroundColor: Colors.transparent,
      foregroundColor: AppColors.violeta,
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text(
            'Clasificaciones',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          Wrap(
            spacing: 8,
            children: ClothingGender.values
                .map(
                  (gender) => FilterChip(
                    label: Text(gender.label),
                    selected: _genders.contains(gender),
                    onSelected: _loading
                        ? null
                        : (selected) {
                            setState(() {
                              if (selected) {
                                _genders.add(gender);
                              } else {
                                _genders.remove(gender);
                              }
                            });
                          },
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 12),
          const Text(
            'Composición',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          SegmentedButton<OutfitComposition>(
            segments: const [
              ButtonSegment(
                value: OutfitComposition.separates,
                label: Text('Superior + inferior'),
              ),
              ButtonSegment(
                value: OutfitComposition.onePiece,
                label: Text('Una pieza'),
              ),
            ],
            selected: {_composition},
            onSelectionChanged: _loading
                ? null
                : (selection) =>
                    setState(() => _composition = selection.first),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Agregar abrigo si hay'),
            value: _includeOuterwear,
            onChanged: _loading
                ? null
                : (value) => setState(() => _includeOuterwear = value ?? false),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Agregar accesorio si hay'),
            value: _includeAccessories,
            onChanged: _loading
                ? null
                : (value) =>
                    setState(() => _includeAccessories = value ?? false),
          ),
          FilledButton.icon(
            onPressed: _loading ? null : _generate,
            icon: _loading
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.shuffle_rounded),
            label: Text(_loading ? 'Combinando…' : 'Generar al azar'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
          if (_outfit case final outfit?) ...[
            const SizedBox(height: 20),
            if (!outfit.isComplete)
              _missingCategories(outfit.missingCategories)
            else ...[
              const Text(
                'Tu conjunto',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              ...outfit.items.map(
                (item) => Card(
                  clipBehavior: Clip.antiAlias,
                  child: SizedBox(
                    height: 120,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 105,
                          height: 120,
                          child: WardrobePhoto(
                            key: ValueKey('outfit-${item.id}-${item.version}'),
                            service: widget.service,
                            itemId: item.id,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${item.category.label} · ${item.sizeLabel}'
                                '${item.sizeSystem == null ? '' : ' (${item.sizeSystem})'}',
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'La selección es aleatoria; no evalúa si las prendas combinan.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _loading ? null : _generate,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Generar otro'),
              ),
            ],
          ],
        ],
      ),
    ),
  );

  Widget _missingCategories(List<WardrobeCategory> categories) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Text(
        'Faltan prendas obligatorias para este conjunto: '
        '${categories.map((category) => category.label).join(', ')}. '
        'Agrega prendas o cambia la composición.',
      ),
    ),
  );
}
