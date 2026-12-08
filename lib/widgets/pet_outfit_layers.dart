import 'package:flutter/material.dart';

import '../data/pet_item_catalog.dart';
import '../data/pet_outfit_cache.dart';
import '../data/pet_pack_service.dart';

import 'pet_item_image.dart';

Iterable<Widget> petOutfitLayers(Iterable<PetItem> equipped) sync* {
  for (final category in [
    PetItemCategory.clothes,
    PetItemCategory.hats,
    PetItemCategory.accessories,
  ]) {
    for (final item in equipped) {
      if (item.category == category) {
        yield PetItemImage(item: item, onPet: true);
      }
    }
  }
}

class PetHomeOutfit extends StatefulWidget {
  const PetHomeOutfit({super.key, this.loadOutfit, this.service});

  final Future<Iterable<PetItem>> Function()? loadOutfit;
  final HttpPetPackService? service;

  @override
  State<PetHomeOutfit> createState() => _PetHomeOutfitState();
}

class _PetHomeOutfitState extends State<PetHomeOutfit> {
  late final _service =
      widget.service ??
      (widget.loadOutfit == null ? HttpPetPackService.current() : null);
  Iterable<PetItem> _items = const [];
  int _request = 0;

  @override
  void initState() {
    super.initState();
    HttpPetPackService.wardrobeChanges.addListener(_refresh);
    final user = _service?.userId;
    final cached = _latest;
    _items = cached ?? const [];
    if (user == null || PetOutfitCache.confirmed(user) == null) {
      _fetch(restore: cached == null);
    }
  }

  List<PetItem>? get _latest {
    final user = _service?.userId;
    return user == null ? null : PetOutfitCache.latest(user);
  }

  Future<void> _fetch({bool restore = false}) async {
    final request = ++_request;
    final load = widget.loadOutfit ?? _service?.loadOutfit;
    if (load == null) return;
    try {
      final user = _service?.userId;
      if (restore && user != null) {
        final stored = await PetOutfitCache.stored(user);
        if (!mounted || request != _request) return;
        setState(() => _items = _latest ?? stored);
        if (stored.isNotEmpty && PetOutfitCache.confirmed(user) == null) {
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted || request != _request) return;
        }
        if (PetOutfitCache.confirmed(user) != null) return;
      }
      final items = await load();
      if (mounted && request == _request) {
        setState(() => _items = _latest ?? items);
      }
    } catch (error) {
      // Keep showing what we have; the next visit tries again.
      debugPrint('Pet outfit did not load: $error');
    }
  }

  void _refresh() {
    final outfit = _latest;
    if (outfit != null && !identical(outfit, _items)) {
      setState(() => _items = outfit);
    } else if (_service?.userId == null) {
      _fetch();
    }
  }

  @override
  void dispose() {
    HttpPetPackService.wardrobeChanges.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Stack(fit: StackFit.expand, children: [...petOutfitLayers(_items)]);
}
