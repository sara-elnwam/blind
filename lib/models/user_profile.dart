import 'package:flutter/foundation.dart';
class UserProfile {
  final String fullName;
  final String conditionDescription;
  final String homeAddress;
  final String emergencyPhoneNumber;
  final String preferredVoice;
  bool isBiometricEnabled;
  final double speechRate;
  final double volume;
  final String localeCode;

  UserProfile({
    required this.fullName,
    required this.conditionDescription,
    required this.homeAddress,
    required this.emergencyPhoneNumber,
    required this.preferredVoice,
    required this.isBiometricEnabled,
    required this.speechRate,
    required this.volume,
    required this.localeCode,
  });

  Map<String, dynamic> toJson() => {
    'fullName': fullName,
    'conditionDescription': conditionDescription,
    'homeAddress': homeAddress,
    'emergencyPhoneNumber': emergencyPhoneNumber,
    'preferredVoice': preferredVoice,
    'isBiometricEnabled': isBiometricEnabled,
    'speechRate': speechRate,
    'volume': volume,
    'localeCode': localeCode,
  };

  static UserProfile fromJson(Map<String, dynamic> json) => UserProfile(
    fullName: json['fullName'] as String? ?? '',
    conditionDescription: json['conditionDescription'] as String? ?? '',
    homeAddress: json['homeAddress'] as String? ?? '',
    emergencyPhoneNumber: json['emergencyPhoneNumber'] as String? ?? '',
    preferredVoice: json['preferredVoice'] as String? ?? 'Kore',
    isBiometricEnabled: json['isBiometricEnabled'] as bool? ?? false,
    speechRate: (json['speechRate'] is num ? json['speechRate'] as num : 0.5).toDouble(),
    volume: (json['volume'] is num ? json['volume'] as num : 1.0).toDouble(),
    localeCode: json['localeCode'] as String? ?? 'ar-SA',
  );
}