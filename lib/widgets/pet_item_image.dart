import 'package:flutter/material.dart';

import '../data/pet_item_catalog.dart';

ImageProvider? petItemImageProvider(PetItem item) {
  if (item.asset case final asset?) return AssetImage(asset);
  if (item.imageUrl case final url?) return NetworkImage(url);
  return null;
}

class PetItemImage extends StatelessWidget {
  const PetItemImage({super.key, required this.item, this.onPet = false});

  final PetItem item;

  /// A layer on the pet shows nothing, rather than an error icon, without art.
  final bool onPet;

  @override
  Widget build(BuildContext context) {
    final Widget placeholder = onPet
        ? const SizedBox.shrink()
        : const Center(
            child: Icon(
              Icons.broken_image_outlined,
              semanticLabel: 'Art unavailable',
            ),
          );
    final image = petItemImageProvider(item);
    if (image == null) return placeholder;
    return Image(
      image: image,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => placeholder,
    );
  }
}
