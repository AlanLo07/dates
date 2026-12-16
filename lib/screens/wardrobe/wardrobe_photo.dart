import 'package:flutter/material.dart';

import '../../models/wardrobe_item.dart';
import '../../services/wardrobe_service.dart';

class WardrobePhoto extends StatefulWidget {
  const WardrobePhoto({
    super.key,
    required this.service,
    required this.itemId,
    this.fit = BoxFit.cover,
  });

  final WardrobeService service;
  final String itemId;
  final BoxFit fit;

  @override
  State<WardrobePhoto> createState() => _WardrobePhotoState();
}

class _WardrobePhotoState extends State<WardrobePhoto> {
  late Future<WardrobeImageUrls> _urls;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant WardrobePhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemId != widget.itemId) _load();
  }

  void _load() {
    _urls = widget.service.getImageUrls(widget.itemId);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<WardrobeImageUrls>(
    future: _urls,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: IconButton(
            tooltip: 'Reintentar cargar imagen',
            onPressed: () => setState(_load),
            icon: const Icon(Icons.broken_image_outlined),
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      }
      return Image.network(
        snapshot.data!.thumbnailUrl,
        fit: widget.fit,
        errorBuilder: (context, error, stackTrace) => Center(
          child: IconButton(
            tooltip: 'Renovar enlace de imagen',
            onPressed: () => setState(_load),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
      );
    },
  );
}
