import 'package:flutter/material.dart';
import 'business_directory_screen.dart';

class VeterinaryServicesScreen extends StatelessWidget {
  final bool servicesMode;
  const VeterinaryServicesScreen({super.key, this.servicesMode = false});

  @override
  Widget build(BuildContext context) => BusinessDirectoryScreen(
    category: servicesMode ? null : 'veterinary',
    servicesMode: servicesMode,
  );
}
