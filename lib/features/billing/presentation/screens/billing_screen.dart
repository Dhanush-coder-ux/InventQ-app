import 'package:flutter/material.dart';
import 'pos_screen.dart';

/// Legacy export wrapper mapping to the native POS Terminal screen
class BillingScreen extends StatelessWidget {
  const BillingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PosScreen();
  }
}
