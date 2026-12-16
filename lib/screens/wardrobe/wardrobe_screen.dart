import 'package:flutter/material.dart';

import '../../models/wardrobe_item.dart';
import '../../services/wardrobe_service.dart';
import '../../utils/colors.dart';
import 'wardrobe_generator_screen.dart';
import 'wardrobe_item_form_screen.dart';
import 'wardrobe_photo.dart';

class WardrobeScreen extends StatefulWidget {
  const WardrobeScreen({super.key});

  @override
  State<WardrobeScreen> createState() => _WardrobeScreenState();
}

class _WardrobeScreenState extends State<WardrobeScreen> {
  final WardrobeService _service = WardrobeService();
  final Set<ClothingGender> _genders = {};
  final Set<WardrobeCategory> _categories = {};
  final Map<String, String> _deleteIdempotencyKeys = {};
  List<WardrobeItem> _items = const [];
  String? _nextCursor;
  String? _error;
  bool _loading = true;
  int _loadId = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({String? cursor}) async {
    final reset = cursor == null;
    final loadId = ++_loadId;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _items = const [];
        _nextCursor = null;
      }
    });
    try {
      final page = await _service.list(
        clothingGenders: _genders.toList(),
        categories: _categories.toList(),
        limit: 20,
        cursor: cursor,
      );
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _items = reset ? page.items : [..._items, ...page.items];
        _nextCursor = page.nextCursor;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _error = wardrobeErrorMessage(error);
        _loading = false;
      });
    }
  }

  Future<void> _openForm([WardrobeItem? item]) async {
    final result = await Navigator.of(context).push<WardrobeItem>(
      MaterialPageRoute(
        builder: (_) => WardrobeItemFormScreen(service: _service, item: item),
      ),
    );
    if (result != null && mounted) await _load();
  }

  Future<void> _openGenerator() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => WardrobeGeneratorScreen(service: _service),
    ),
  );

  Future<void> _delete(WardrobeItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar prenda'),
        content: Text('¿Quieres eliminar "${item.name}" del armario?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final operationId = '${item.id}:${item.version}';
    final idempotencyKey = _deleteIdempotencyKeys.putIfAbsent(
      operationId,
      WardrobeService.newIdempotencyKey,
    );
    try {
      await _service.delete(item: item, idempotencyKey: idempotencyKey);
      _deleteIdempotencyKeys.remove(operationId);
      if (mounted) await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(wardrobeErrorMessage(error))),
      );
    }
  }

  void _toggleGender(ClothingGender gender, bool selected) {
    setState(() {
      if (selected) {
        _genders.add(gender);
      } else {
        _genders.remove(gender);
      }
    });
    _load();
  }

  void _toggleCategory(WardrobeCategory category, bool selected) {
    setState(() {
      if (selected) {
        _categories.add(category);
      } else {
        _categories.remove(category);
      }
    });
    _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppBar(
      title: const Text('Nuestro armario'),
      backgroundColor: Colors.transparent,
      foregroundColor: AppColors.violeta,
      actions: [
        IconButton(
          tooltip: 'Generar conjunto',
          onPressed: _openGenerator,
          icon: const Icon(Icons.shuffle_rounded),
        ),
        IconButton(
          tooltip: 'Agregar prenda',
          onPressed: () => _openForm(),
          icon: const Icon(Icons.add_rounded),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _filters(),
          Expanded(
            child: _loading && _items.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : _error != null && _items.isEmpty
                ? _errorState()
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                      children: [
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              _error!,
                              style: const TextStyle(color: Colors.red),
                            ),
                          ),
                        if (_items.isEmpty)
                          const Padding(
                            padding: EdgeInsets.only(top: 72),
                            child: Center(
                              child: Text(
                                'Aún no hay prendas con estos filtros.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        else
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final columns = constraints.maxWidth >= 900
                                  ? 4
                                  : constraints.maxWidth >= 600
                                  ? 3
                                  : 2;
                              return GridView.builder(
                                itemCount: _items.length,
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: columns,
                                      crossAxisSpacing: 12,
                                      mainAxisSpacing: 12,
                                      childAspectRatio: 0.68,
                                    ),
                                itemBuilder: (context, index) =>
                                    _itemCard(_items[index]),
                              );
                            },
                          ),
                        if (_nextCursor != null)
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 18),
                              child: OutlinedButton.icon(
                                onPressed: _loading
                                    ? null
                                    : () => _load(cursor: _nextCursor),
                                icon: const Icon(Icons.expand_more),
                                label: Text(_loading ? 'Cargando…' : 'Cargar más'),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    ),
  );

  Widget _filters() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Clasificación',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        Wrap(
          spacing: 6,
          children: ClothingGender.values
              .map(
                (gender) => FilterChip(
                  label: Text(gender.label),
                  selected: _genders.contains(gender),
                  onSelected: (selected) => _toggleGender(gender, selected),
                ),
              )
              .toList(),
        ),
        const Text(
          'Tipo de prenda',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        Wrap(
          spacing: 6,
          runSpacing: -8,
          children: WardrobeCategory.values
              .map(
                (category) => FilterChip(
                  label: Text(category.label),
                  selected: _categories.contains(category),
                  onSelected: (selected) =>
                      _toggleCategory(category, selected),
                ),
              )
              .toList(),
        ),
      ],
    ),
  );

  Widget _itemCard(WardrobeItem item) => Card(
    clipBehavior: Clip.antiAlias,
    margin: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: WardrobePhoto(
            key: ValueKey('${item.id}-${item.version}'),
            service: _service,
            itemId: item.id,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 4, 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Acciones de ${item.name}',
                onSelected: (action) {
                  if (action == 'edit') _openForm(item);
                  if (action == 'delete') _delete(item);
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'edit', child: Text('Editar')),
                  PopupMenuItem(value: 'delete', child: Text('Eliminar')),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
          child: Text(
            '${item.clothingGender.label} · ${item.category.label} · '
            '${item.sizeLabel}'
            '${item.sizeSystem == null ? '' : ' (${item.sizeSystem})'}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    ),
  );

  Widget _errorState() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _error ?? 'No se pudo cargar el armario.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _load, child: const Text('Reintentar')),
        ],
      ),
    ),
  );
}
