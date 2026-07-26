import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sure_wholesaler/core/constants/app_constants.dart';
import 'package:url_launcher/url_launcher.dart';

class TermsAndConditions extends ConsumerWidget {
  const TermsAndConditions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Terms & Conditions"),
        centerTitle: true,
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
                  "Terms and Conditions",
                  style: textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  "Last updated: May 26, 2026",
                  style: textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                Text(
                  "Please read these terms and conditions carefully before using Our Service.",
                  style: textTheme.bodyMedium?.copyWith(height: 1.4),
                ),
                const SizedBox(height: 16),
                
                _section(
                  context,
                  "1. Service Overview",
                  "VKart provides two types of delivery services:\n"
                  "• Quick Delivery: Immediate delivery of available products.\n"
                  "• Scheduled Delivery: Planned delivery within a 15 km radius of our warehouse.",
                ),

                _section(
                  context,
                  "2. Subscription Services",
                  "We offer subscription-based delivery for daily essentials (e.g., milk basket services):\n"
                  "• Advance Payment: A 50% advance payment is mandatory for all subscription products.\n"
                  "• Monthly Bucket: Subscription orders are managed through a monthly bucket system.\n"
                  "• Vendor Acceptance: All monthly subscription orders are subject to vendor acceptance before they become active.",
                ),

                _section(
                  context,
                  "3. Payments and Wallet",
                  "• Wallet Balance: Applicable for Quick Delivery orders and subscription reserves.\n"
                  "• Payment Reservation: Wallet funds may be reserved for 1 week or 1 month for active subscriptions.\n"
                  "• Cash on Delivery (COD): Available for eligible products and locations.\n"
                  "• Billing: Digital invoices will be generated and sent via WhatsApp (using Facebook API) or Email.",
                ),

                _section(
                  context,
                  "4. Ordering and Delivery",
                  "• Pack Variants: Products may be available in multiple pack variants (e.g., 500ml, 1L).\n"
                  "• OTP Verification: For security, a mandatory OTP verification at the time of delivery is required to confirm order receipt.\n"
                  "• Area Restrictions: Products that are out of stock or not deliverable in your specific area will not be available for Quick Delivery.",
                ),

                _section(
                  context,
                  "5. User Account and Authentication",
                  "• Access: Your account is secured via mobile OTP verification.\n"
                  "• Profile: You are responsible for maintaining accurate delivery addresses and contact information.",
                ),

                _section(
                  context,
                  "Acknowledgment",
                  "By accessing or using the Service You agree to be bound by these Terms and Conditions. If You disagree with any part of these Terms and Conditions then You may not access the Service.\n\n"
                  "You represent that you are over the age of 18. The Company does not permit those under 18 to use the Service.",
                ),

                _section(
                  context,
                  "Limitation of Liability",
                  "The Company shall not be liable for any delays in delivery due to circumstances beyond our control, including but not limited to traffic, weather, or vendor stock issues.",
                ),

                _section(
                  context,
                  "Contact Us",
                  "If you have any questions about these Terms and Conditions, You can contact us:\n\nBy email: surewholesaler@gmail.com",
                ),
                const SizedBox(height: 8),
                Center(
                  child: TextButton.icon(
                    onPressed: () => _launchUrl('mailto:surewholesaler@gmail.com'),
                    icon: const Icon(Icons.email_outlined, size: 18),
                    label: const Text('surewholesaler@gmail.com'),
                  ),
                ),
                const Divider(height: 32),
                _section(
                  context,
                  "Online Documents",
                  "You can also view our full legal documents online for the most up-to-date information:",
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.description_outlined, color: Colors.indigo),
                  title: const Text("Full Terms of Service"),
                  subtitle: const Text("Open in browser"),
                  trailing: const Icon(Icons.open_in_new, size: 20),
                  onTap: () => _launchUrl(AppConfig.termsOfServiceUrl),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.privacy_tip_outlined, color: Colors.indigo),
                  title: const Text("Privacy Policy"),
                  subtitle: const Text("Open in browser"),
                  trailing: const Icon(Icons.open_in_new, size: 20),
                  onTap: () => _launchUrl(AppConfig.privacyPolicyUrl),
                ),
                const SizedBox(height: 16),
                Center(
                  child: Text(
                    "Last updated: May 26, 2026",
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
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Widget _section(BuildContext context, String title, String body) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style:
              textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text(
            body,
            style: textTheme.bodyMedium?.copyWith(height: 1.4),
          ),
        ],
      ),
    );
  }
}
