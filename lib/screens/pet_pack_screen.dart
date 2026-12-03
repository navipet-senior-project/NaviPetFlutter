import 'package:flutter/material.dart';

import '../data/pet_pack_service.dart';
import 'pet_collection_screen.dart';

class PetPackScreen extends StatelessWidget {
  const PetPackScreen({super.key, this.service});
  final PetPackService? service;

  @override
  Widget build(BuildContext context) =>
      PetCollectionScreen(PetCollectionPage.packs, service: service);
}
