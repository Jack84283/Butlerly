import 'package:flutter/material.dart';

/// Appearance-independent payment source identity.
abstract final class ButlerlyPaymentSourceTokens {
  static const background = Colors.white;
  static const genericGold = Color(0xFF946B24);
  static const compactWidth = 32.0;
  static const compactHeight = 16.0;
  static const compactRadius = 3.0;
  static const standardWidth = 48.0;
  static const standardHeight = 32.0;
  static const standardRadius = 6.0;
  static const wideArtwork = {'visa', 'discover', 'mastercard', 'venmo'};

  static double horizontalPadding(String mark, {required bool compact}) {
    if (compact) {
      return switch (mark) {
        'visa' => 4.0,
        'discover' => 2.0,
        'mastercard' => 6.0,
        'venmo' => 1.0,
        'americanExpress' || 'paypal' || 'alipay' || 'wechatPay' => 9.0,
        _ => 4.0,
      };
    }
    return switch (mark) {
      'venmo' || 'mastercard' => 6.0,
      'visa' || 'discover' => 4.0,
      _ => 10.0,
    };
  }

  static double verticalPadding(String mark, {required bool compact}) {
    if (!compact) return 2.0;
    return const {
          'americanExpress',
          'paypal',
          'alipay',
          'wechatPay',
        }.contains(mark)
        ? 1.0
        : 0.0;
  }
}
