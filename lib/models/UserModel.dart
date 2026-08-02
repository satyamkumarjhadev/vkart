// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:cloud_firestore/cloud_firestore.dart';

class UserModel {
  final String userId;

  /* ------------------ BASIC ------------------ */
  final String userName;
  final String email;
  final String mobileNo; 
  final String city;

  /* ------------------ TOKENS ------------------ */
  final List<String> fcmTokens;

  /* ------------------ COUPONS ------------------ */
  /// couponCode → timesUsed (FAST ACCESS ONLY,  source of truth)< cid< times>
  final Map<String, int> usedCoupons;

  /* ------------------ TIME ------------------ */
  final DateTime createdAt;
  final DateTime? updatedAt;
  final bool isProfileCreated;

  const UserModel({
    required this.userId,
    required this.userName,
    required this.email,
    required this.mobileNo, 
    required this.city,
    required this.fcmTokens,
    required this.usedCoupons,
    required this.createdAt,
    required this.updatedAt,
    required this.isProfileCreated,
  });

  /* ------------------------------------------------ */
  /*                  FROM MAP                        */
  /* ------------------------------------------------ */

  factory UserModel.fromMap(Map<String, dynamic> m, String id) {
    return UserModel(
      userId: id,
      userName: m['userName'] ?? m['name'] ?? '',
      email: m['email'] ?? '',
      mobileNo: m['mobileNo'] ?? '',
     
      city: m['city'] ?? '',
      isProfileCreated: m['isProfileCreated'] ?? false,
      fcmTokens: List<String>.from(m['fcmTokens'] ?? []),
      usedCoupons: Map<String, int>.from(
        (m['usedCoupons'] as Map?)?.map(
              (k, v) => MapEntry(k as String, (v as num).toInt()),
            ) ??
            {},
      ),
      createdAt: _parseTimestamp(m['createdAt']) ?? DateTime.now(),
      updatedAt: _parseTimestamp(m['updatedAt']),
    );
  }

  static DateTime? _parseTimestamp(dynamic value) {
    if (value == null) return null;
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  /* ------------------------------------------------ */
  /*                   TO MAP                         */
  /* ------------------------------------------------ */

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'userName': userName,
      'email': email,
      'mobileNo': mobileNo,
      
      'city': city,
      'fcmTokens': fcmTokens,
      'usedCoupons': usedCoupons,

      /// ✅ fixed correct key
      'isProfileCreated': isProfileCreated,

      /// ⚡ Prefer server timestamp when writing
      'createdAt': Timestamp.fromDate(createdAt),

      /// ✅ safe null handling
      'updatedAt': updatedAt != null
          ? Timestamp.fromDate(updatedAt!)
          : FieldValue.serverTimestamp(),
    };
  }

  /* ------------------------------------------------ */
  /*                   EMPTY                          */
  /* ------------------------------------------------ */

  factory UserModel.empty() {
    return UserModel(
      userId: '',
      userName: '',
      email: '',
      mobileNo: '',
      
      city: '',
      fcmTokens: const [],
      usedCoupons: const {},
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      isProfileCreated: false,
    );
  }

  /* ------------------------------------------------ */
  /*                  COPY WITH                       */
  /* ------------------------------------------------ */

  UserModel copyWith({
    String? userName,
    String? email,
    String? mobileNo,
    String? city,
    List<String>? fcmTokens,
    Map<String, int>? usedCoupons,
    DateTime? updatedAt,
    bool? isProfileCreated,
  }) {
    return UserModel(
      userId: userId,
      userName: userName ?? this.userName,
      email: email ?? this.email,
      mobileNo: mobileNo ?? this.mobileNo,
      city: city ?? this.city,
      fcmTokens: fcmTokens ?? this.fcmTokens,
      usedCoupons: usedCoupons ?? this.usedCoupons,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isProfileCreated: isProfileCreated ?? this.isProfileCreated,
    );
  }

  /* ------------------------------------------------ */
  /*              COUPON HELPERS                      */
  /* ------------------------------------------------ */

  /// Increment coupon usage locally (UI cache)
  Map<String, int> incrementCouponUsage(String code) {
    final updated = Map<String, int>.from(usedCoupons);
    updated[code] = (updated[code] ?? 0) + 1;
    return updated;
  }

  /// Get how many times user used a coupon
  int getCouponUsage(String code) {
    return usedCoupons[code] ?? 0;
  }
}
