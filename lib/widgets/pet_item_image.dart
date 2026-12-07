import 'package:flutter/material.dart';

import '../data/pet_item_catalog.dart';

ImageProvider? petItemImageProvider(PetItem item) {
  if (item.asset case final asset?) return AssetImage(asset);
  if (item.imageUrl case final url?) return NetworkImage(url);
  return null;
}

class PetItemImage extends StatelessWidget {
  const PetItemImage({super.key, required this.item});

  final PetItem item;

  @override
  Widget build(BuildContext context) {
    const placeholder = Center(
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
