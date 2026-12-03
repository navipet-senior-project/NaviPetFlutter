import 'package:flutter/material.dart';

import '../data/pet_pack_service.dart';
import 'pet_collection_screen.dart';

class PetCustomizationScreen extends StatelessWidget {
  const PetCustomizationScreen({
    super.key,
    this.wardrobe = false,
    this.service,
  });

  final bool wardrobe;
  final PetPackService? service;

  @override
  Widget build(BuildContext context) => PetCollectionScreen(
    wardrobe ? PetCollectionPage.wardrobe : PetCollectionPage.store,
    service: service,
  );
}
