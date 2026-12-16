import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/wardrobe_item.dart';
import '../../services/upload_service.dart';
import '../../services/wardrobe_service.dart';
import '../../utils/colors.dart';
import 'wardrobe_photo.dart';

class WardrobeItemFormScreen extends StatefulWidget {
  const WardrobeItemFormScreen({
    super.key,
    required this.service,
    this.item,
  });

  final WardrobeService service;
  final WardrobeItem? item;

  @override
  State<WardrobeItemFormScreen> createState() => _WardrobeItemFormScreenState();
}

class _WardrobeItemFormScreenState extends State<WardrobeItemFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _sizeController;
  late final TextEditingController _sizeSystemController;
  late WardrobeCategory _category;
  late ClothingGender _gender;
  Uint8List? _imageBytes;
  String? _imageType;
  String? _confirmedImageUploadId;
  String? _mutationFingerprint;
  String? _mutationIdempotencyKey;
  bool _saving = false;

  bool get _isEditing => widget.item != null;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _nameController = TextEditingController(text: item?.name ?? '');
    _sizeController = TextEditingController(text: item?.sizeLabel ?? '');
    _sizeSystemController = TextEditingController(text: item?.sizeSystem ?? '');
    _category = item?.category ?? WardrobeCategory.upper;
    _gender = item?.clothingGender ?? ClothingGender.unisex;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _sizeController.dispose();
    _sizeSystemController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final picked = await UploadService().pickImageForWardrobe();
      if (picked == null || !mounted) return;
      final contentType = detectWardrobeImageType(picked.bytes);
      if (contentType == null ||
          picked.bytes.length > WardrobeService.maxImageBytes) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Elige una imagen JPEG, PNG o WebP de hasta 5 MiB.'),
          ),
        );
        return;
      }
      setState(() {
        _imageBytes = picked.bytes;
        _imageType = contentType;
        _confirmedImageUploadId = null;
        _mutationFingerprint = null;
        _mutationIdempotencyKey = null;
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(wardrobeErrorMessage(error))),
      );
    }
  }

  String? _validateText(
    String? value, {
    required int max,
    required String label,
  }) {
    final text = value?.trim() ?? '';
    if (text.isEmpty || text.length > max) {
      return '$label debe tener entre 1 y $max caracteres.';
    }
    if (RegExp(r'[\x00-\x1F\x7F]').hasMatch(text)) {
      return '$label no puede contener caracteres de control.';
    }
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_isEditing && _imageBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecciona una imagen para la prenda.')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      String? imageUploadId;
      if (_imageBytes != null) {
        _confirmedImageUploadId ??= await widget.service.uploadAndConfirmImage(
          bytes: _imageBytes!,
          contentType: _imageType!,
        );
        imageUploadId = _confirmedImageUploadId;
      }
      final sizeSystem = _sizeSystemController.text.trim();
      final fingerprint = jsonEncode({
        'id': widget.item?.id,
        'version': widget.item?.version,
        'name': _nameController.text.trim(),
        'category': _category.apiValue,
        'clothingGender': _gender.apiValue,
        'sizeLabel': _sizeController.text.trim(),
        'sizeSystem': sizeSystem.isEmpty ? null : sizeSystem,
        'imageUploadId': imageUploadId,
      });
      if (_mutationFingerprint != fingerprint) {
        _mutationFingerprint = fingerprint;
        _mutationIdempotencyKey = WardrobeService.newIdempotencyKey();
      }
      final WardrobeItem saved;
      if (_isEditing) {
        saved = await widget.service.update(
          id: widget.item!.id,
          version: widget.item!.version,
          name: _nameController.text,
          category: _category,
          clothingGender: _gender,
          sizeLabel: _sizeController.text,
          sizeSystem: sizeSystem.isEmpty ? null : sizeSystem,
          imageUploadId: imageUploadId,
          idempotencyKey: _mutationIdempotencyKey!,
        );
      } else {
        saved = await widget.service.create(
          name: _nameController.text,
          category: _category,
          clothingGender: _gender,
          sizeLabel: _sizeController.text,
          sizeSystem: sizeSystem.isEmpty ? null : sizeSystem,
          imageUploadId: imageUploadId!,
          idempotencyKey: _mutationIdempotencyKey!,
        );
      }
      if (mounted) Navigator.of(context).pop(saved);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(wardrobeErrorMessage(error))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(_isEditing ? 'Editar prenda' : 'Agregar prenda'),
        backgroundColor: Colors.transparent,
        foregroundColor: AppColors.violeta,
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Card(
                child: ListTile(
                  leading: Icon(Icons.public_rounded),
                  title: Text(
                    'Las imágenes finales son públicas: cualquiera que tenga '
                    'el enlace puede verlas.',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _imagePicker(),
              const SizedBox(height: 20),
              TextFormField(
                controller: _nameController,
                maxLength: 120,
                decoration: const InputDecoration(
                  labelText: 'Nombre',
                  border: OutlineInputBorder(),
                ),
                validator: (value) =>
                    _validateText(value, max: 120, label: 'El nombre'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<WardrobeCategory>(
                value: _category,
                decoration: const InputDecoration(
                  labelText: 'Tipo de prenda',
                  border: OutlineInputBorder(),
                ),
                items: WardrobeCategory.values
                    .map(
                      (category) => DropdownMenuItem(
                        value: category,
                        child: Text(category.label),
                      ),
                    )
                    .toList(),
                onChanged: _saving
                    ? null
                    : (value) {
                        if (value != null) setState(() => _category = value);
                      },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<ClothingGender>(
                value: _gender,
                decoration: const InputDecoration(
                  labelText: 'Clasificación',
                  border: OutlineInputBorder(),
                ),
                items: ClothingGender.values
                    .map(
                      (gender) => DropdownMenuItem(
                        value: gender,
                        child: Text(gender.label),
                      ),
                    )
                    .toList(),
                onChanged: _saving
                    ? null
                    : (value) {
                        if (value != null) setState(() => _gender = value);
                      },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _sizeController,
                maxLength: 40,
                decoration: const InputDecoration(
                  labelText: 'Talla (por ejemplo, M o unitalla)',
                  border: OutlineInputBorder(),
                ),
                validator: (value) =>
                    _validateText(value, max: 40, label: 'La talla'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _sizeSystemController,
                maxLength: 24,
                decoration: const InputDecoration(
                  labelText: 'Sistema de talla (opcional)',
                  hintText: 'EU, US, MX…',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.length > 24 ||
                      RegExp(r'[\x00-\x1F\x7F]').hasMatch(text)) {
                    return 'El sistema debe tener hasta 24 caracteres.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(_saving ? 'Guardando…' : 'Guardar prenda'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _imagePicker() => InkWell(
    onTap: _saving ? null : _pickImage,
    borderRadius: BorderRadius.circular(16),
    child: Container(
      height: 220,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.black12),
      ),
      clipBehavior: Clip.antiAlias,
      child: _imageBytes != null
          ? Image.memory(_imageBytes!, fit: BoxFit.contain)
          : _isEditing
          ? Stack(
              fit: StackFit.expand,
              children: [
                WardrobePhoto(
                  service: widget.service,
                  itemId: widget.item!.id,
                  fit: BoxFit.contain,
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    color: Colors.black54,
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    child: const Text(
                      'La imagen actual se conservará. Toca para reemplazarla.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ],
            )
          : const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_photo_alternate_outlined, size: 38),
                  SizedBox(height: 8),
                  Text('Seleccionar imagen'),
                ],
              ),
            ),
    ),
  );
}
