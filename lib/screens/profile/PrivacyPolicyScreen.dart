import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sure_wholesaler/core/constants/app_constants.dart';
import 'package:url_launcher/url_launcher.dart';

class Privacypolicyscreen extends ConsumerStatefulWidget {
  const Privacypolicyscreen({super.key});

  @override
  ConsumerState<ConsumerStatefulWidget> createState() =>
      _PrivacypolicyscreenState();
}

class _PrivacypolicyscreenState extends ConsumerState<Privacypolicyscreen> {
  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Privacy Policy"),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Privacy Policy",
                  style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),

                _section(
                  context,
                  "1. Information We Collect",
                  "To provide our grocery and subscription services, we collect:\n"
                  "• Personal Details: Your full name and profile picture to personalize your experience.\n"
                  "• Contact Information: Mobile number for secure OTP-based authentication and email address for generating official bills and invoices.\n"
                  "• Delivery Addresses: We allow you to manage multiple addresses for your convenience.\n"
                  "• Location Data: We access your location to verify if you are within our 15 km service radius and to show deliverable products in your area.\n"
                  "• Wallet Information: We track your wallet balance and transaction history for quick delivery payments and subscription reserves.",
                ),

                _section(
                  context,
                  "2. How We Use Data",
                  "• Order Fulfillment: Processing quick, scheduled, and daily subscription deliveries.\n"
                  "• Subscriptions: Managing your daily product buckets, tracking recurring deliveries, and handling 50% advance payments.\n"
                  "• Verification: Using OTP at the time of delivery to ensure secure order confirmation.\n"
                  "• Communication: We use the Facebook API to send digital invoices and order updates via WhatsApp, as well as email notifications.",
                ),

                _section(
                  context,
                  "3. Third-Party Services",
                  "We may use third-party services to enhance our platform:\n"
                  "• Facebook API: Used specifically for integrating WhatsApp business services to send you automated bills, invoices, and order confirmations.\n"
                  "• Payment Gateways: To process wallet top-ups and subscription payments securely.",
                ),

                _section(
                  context,
                  "4. Delivery & Availability",
                  "We use your data to filter products based on stock availability and regional deliverability within our 15 km service radius. If a product is out of stock or undeliverable in your area, it will be hidden from the Quick Delivery catalog.",
                ),

                _section(
                  context,
                  "5. Data Security",
                  "Your personal information is protected using modern encryption and secure authentication practices. Wallet details are handled with strict security protocols. We may reserve funds in your wallet for 1 week or up to 1 month for scheduled subscription deliveries to ensure seamless fulfillment.",
                ),

                _section(
                  context,
                  "6. Contact Us",
                  "If you have any questions regarding your privacy, please contact our support team at ${AppConfig.supportEmail}.",
                ),

                const Divider(height: 32),

                _section(
                  context,
                  "Online Documents",
                  "For more detailed information, you can view our full legal documents online:",
                ),

                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.privacy_tip_outlined, color: Colors.indigo),
                  title: const Text("Detailed Privacy Policy"),
                  subtitle: const Text("Open in browser"),
                  trailing: const Icon(Icons.open_in_new, size: 20),
                  onTap: () => _launchUrl(AppConfig.privacyPolicyUrl),
                ),

                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.description_outlined, color: Colors.indigo),
                  title: const Text("Terms of Service"),
                  subtitle: const Text("Open in browser"),
                  trailing: const Icon(Icons.open_in_new, size: 20),
                  onTap: () => _launchUrl(AppConfig.termsOfServiceUrl),
                ),

                const SizedBox(height: 20),

                Center(
                  child: Text(
                    "Last updated: May 2026",
                    style: textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _launchUrl(String url) async {
    final Uri uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not launch $url')),
        );
      }
    }
  }

  /// Reusable section widget
  Widget _section(BuildContext context, String title, String body) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(body, style: textTheme.bodyMedium?.copyWith(height: 1.4)),
        ],
      ),
    );
  }
}
