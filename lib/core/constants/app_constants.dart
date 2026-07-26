import 'package:flutter/material.dart';
export 'package:sure_wholesaler/core/constants/app_colors.dart';

// =============================================================
// APP CONSTANTS  —  Single source of truth for all client config
//
// CLONING CHECKLIST (change only these files for a new client):
//   1. AppConfig below          ← app name, bundle ID, phone/currency, support
//   2. AppColors.brandSeed      ← brand color  (app_colors.dart)
//   3. AssetConstants           ← logo + illustrations  (asset_constants.dart)
//   4. pubspec.yaml             ← package name, version, app description
//   5. .env  (or .env.local)    ← Firebase project credentials
//   Everything else reads from these five locations.
// =============================================================

// -------------------------------------------------------------
// CLIENT CONFIG  ← change these for each client/white-label
// -------------------------------------------------------------
class AppConfig {
  /// Display name shown in the app bar, splash, login, etc.
  static const String appName = 'VKart';

  /// Short tagline shown below the logo on auth screens
  static const String tagline = 'Fresh. Green. Delivered.';

  /// App description (used in pubspec / store listings)
  static const String description = 'An eco-friendly grocery e-commerce app.';

  /// Android package name / iOS bundle ID
  static const String bundleId = 'com.ecogrocery.app';

  /// Semantic version shown in the About / upgrade prompt
  static const String appVersion = '1.0.0';

  /// Country phone prefix shown on the OTP/login screen
  static const String phonePrefix = '+91';

  /// Currency symbol used across the app — also see formatPrice() below
  static const String currencySymbol = '₹';

  /// Firestore collection prefix — ALL eco_* collections are composed from this.
  /// Change to e.g. 'freshmart_' and every collection name updates automatically.
  static const String collectionPrefix = '';

  /// Company / support contact
  static const String supportEmail = 'Vkartt@gmail.com';
  static const String supportPhone = '9430424595';
  static const String legalCompanyName = 'VKart';
  static const String splashSubtitle = 'Fresh groceries delivered fast to your doorstep';
  static const String launcherIconResource = 'resource://mipmap/ic_launcher';

  /// Format a price value with the client's currency symbol.
  /// Use this instead of hardcoding '₹' in screens.
  static String formatPrice(double amount, {int decimals = 2}) => '$currencySymbol${amount.toStringAsFixed(decimals)}';

  static String privacyPolicyUrl = 'https://privacy.creatorsmind.co.in/surewholesaler-app-privacy-policy/';
  static String termsOfServiceUrl = 'https://www.termsfeed.com/live/7a456bd0-997e-41bd-b1e4-a43996a59700';
}

// -------------------------------------------------------------
// API ENDPOINTS
// -------------------------------------------------------------
class AppEndpoints {
  /// India states/cities lookup (used in AddNewAddressBottomSheet)
  static const String locationApi = 'https://india-location-hub.in/api/locations/states';
}

// -------------------------------------------------------------
// NOTIFICATION CHANNELS  (AwesomeNotifications keys)
// -------------------------------------------------------------
class NotificationChannels {
  static const String basic = 'basic_channel';
  static const String basicName = 'Basic Notifications';
  static const String basicDescription = 'General notifications';
  static const String scheduled = 'scheduled_channel';
  static const String scheduledName = 'Scheduled Notifications';
  static const String scheduledDescription = 'Scheduled reminders';
  static const String fcm = 'fcm_channel';
  static const String fcmName = 'FCM Notifications';
  static const String fcmDescription = 'Firebase Cloud Messaging';
}

// -------------------------------------------------------------
// FIRESTORE COLLECTIONS
// All names are built from AppConfig.collectionPrefix so that
// changing the prefix once renames every collection.
// Exception: 'brands' is a shared global collection (no prefix).
// -------------------------------------------------------------
class AppCollections {
  static const String _p = AppConfig.collectionPrefix;

  static const String admin = '${_p}admin';
  static const String users = '${_p}users';
  static const String products = '${_p}products';
  static const String variants = '${_p}variants';
  static const String inventories = '${_p}inventories';
  static const String warehouses = '${_p}warehouses';
  static const String orders = '${_p}orders';
  static const String cart = '${_p}cart';
  static const String categories = '${_p}categories';
  static const String brands = 'brands'; // shared / unnamespaced
  static const String sliders = '${_p}sliders';
  static const String addresses = '${_p}addresses';
  static const String notifications = '${_p}notifications';
  static const String coupon = '${_p}coupon';
  static const String couponUsages = '${_p}coupon_usages';
  static const String stockAlerts = '${_p}stock_alerts';
  static const String favorites = '${_p}fevorites'; // Firestore name kept as-is
  static const String subscriptions = '${_p}subscriptions';
  static const String flashSales = '${_p}flash_sales';
  static const String wallets = '${_p}wallets';
  static const String walletTransactions = '${_p}wallet_transactions';
  static const String creditConfig = '${_p}credit_config';
  static const String creditPackages = '${_p}credit_packages';
  static const String productReviews = '${_p}product_reviews';
  static const String productCampaign = '${_p}product_campaign';
  static const String searchLogs = '${_p}search_logs';
  static const String popularSearches = '${_p}popular_searches';
}

// -------------------------------------------------------------
// UI / LAYOUT
// -------------------------------------------------------------
class AppDimensions {
  /// Base design canvas fed to flutter_screenutil
  static const Size designSize = Size(392, 850);

  static const double borderRadiusSmall = 8;
  static const double borderRadiusMedium = 12;
  static const double borderRadiusLarge = 16;

  static const double paddingSmall = 8;
  static const double paddingMedium = 16;
  static const double paddingLarge = 24;
}

// -------------------------------------------------------------
// STRINGS — UI copy that varies per client
// -------------------------------------------------------------
class AppStrings {
  // Section headers

  static const String featuredBrands = 'Featured Brands';
  static const String newArrivals = 'New Arrivals';

  // Category page labels
  static const String brandsLabel = 'Brands';
  static const String brandsSubtitle = 'Popular brands';
  static const String categoriesLabel = 'Categories';
  static const String categoriesSubtitle = 'Product categories';
  static const String highMarginLabel = 'High Margin Store';
  static const String highMarginSubtitle = 'Premium products';
  static const String regionalBrandsLabel = 'Regional Brands Store';
  static const String regionalBrandsSubtitle = 'Local specialties';

  // Auth screen
  static const String otpSentMessage = 'We have sent a verification code to your mobile number.';
  static const String loginButtonLabel = 'Login';
  static const String verifyButtonLabel = 'Verify OTP';
  static const String resendOtpLabel = 'Resend OTP';

  // Orders
  static const String orderPlaced = 'Order Placed';
  static const String orderAccepted = 'Accepted';
  static const String orderRiderAssigned = 'Rider Assigned';
  static const String orderOutForDelivery = 'Out for Delivery';
  static const String orderDelivered = 'Delivered';
  static const String orderCancelled = 'Cancelled';
  static const String orderDelayed = 'Delayed';

  // Generic
  static const String loading = 'Loading…';
  static const String retry = 'Retry';
  static const String cancel = 'Cancel';
  static const String confirm = 'Confirm';
  static const String save = 'Save';
  static const String noData = 'Nothing here yet.';
}
