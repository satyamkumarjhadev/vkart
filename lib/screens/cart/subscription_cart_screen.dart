import 'package:flutter/material.dart';
import 'package:sure_wholesaler/screens/cart/Cart_Screen.dart';

class SubscriptionCartScreen extends StatelessWidget {
  const SubscriptionCartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const CartScreen(
      subscriptionOnly: true,
    );
  }
}
