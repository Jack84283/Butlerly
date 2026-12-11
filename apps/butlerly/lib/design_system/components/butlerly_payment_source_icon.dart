import 'package:butlerly/design_system/components/butlerly_issuer_catalog.dart';
import 'package:butlerly/design_system/tokens/butlerly_payment_source.dart';
import 'package:butlerly_finance_domain/butlerly_finance_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Recognized card networks and wallet providers, stored independently of banks.
const cardPaymentNetworkLabels = <String, String>{
  'visa': 'Visa',
  'mastercard': 'Mastercard',
  'discover': 'Discover',
  'americanExpress': 'American Express',
  'jcb': 'JCB',
  'dinersClub': 'Diners Club',
};

const walletPaymentProviderLabels = <String, String>{
  'paypal': 'PayPal',
  'venmo': 'Venmo',
  'applePay': 'Apple Pay',
  'googlePay': 'Google Pay',
  'alipay': 'Alipay',
  'wechatPay': 'WeChat Pay',
};

/// Only matches explicitly named networks, never an issuer or last-four digits.
String? paymentNetworkFromText(String? input) {
  if (input == null || input.trim().isEmpty) return null;
  final raw = input.toLowerCase();
  if (raw.contains('支付宝')) return 'alipay';
  if (raw.contains('微信支付') || raw.contains('微信钱包')) {
    return 'wechatPay';
  }
  final normalized =
      ' ${input.toLowerCase().replaceAll(RegExp(r'[^a-z]+'), ' ').trim()} ';
  if (normalized.contains(' american express ') ||
      normalized.contains(' amex ')) {
    return 'americanExpress';
  }
  if (normalized.contains(' mastercard ') ||
      normalized.contains(' master card ')) {
    return 'mastercard';
  }
  if (normalized.contains(' discover ')) return 'discover';
  if (normalized.contains(' visa ')) return 'visa';
  if (normalized.contains(' jcb ')) return 'jcb';
  if (normalized.contains(' diners club ')) return 'dinersClub';
  if (normalized.contains(' paypal ') || normalized.contains(' pay pal ')) {
    return 'paypal';
  }
  if (normalized.contains(' venmo ')) return 'venmo';
  if (normalized.contains(' apple pay ')) return 'applePay';
  if (normalized.contains(' google pay ') || normalized.contains(' gpay ')) {
    return 'googlePay';
  }
  if (normalized.contains(' alipay ') || normalized.contains(' ali pay ')) {
    return 'alipay';
  }
  if (normalized.contains(' wechat pay ') ||
      normalized.contains(' wechatpay ') ||
      normalized.contains(' weixin pay ') ||
      normalized.contains(' weixinpay ')) {
    return 'wechatPay';
  }
  return null;
}

String paymentMarkFor(PaymentSource source) {
  if (source.type == PaymentSourceType.cash) return 'cash';
  // Older payment sources often used the default Account type for wallets.
  // Resolve an explicitly named wallet for its icon only, without changing
  // the source's saved type or treating its bank issuer as a wallet provider.
  if (source.type == PaymentSourceType.account) {
    final stored = paymentNetworkFromText(source.network);
    final named = paymentNetworkFromText(
      '${source.displayIdentity ?? ''} ${source.name}',
    );
    if (walletPaymentProviderLabels.containsKey(source.network)) {
      return source.network!;
    }
    if (walletPaymentProviderLabels.containsKey(stored)) return stored!;
    return walletPaymentProviderLabels.containsKey(named) ? named! : 'account';
  }
  final named = paymentNetworkFromText(
    '${source.displayIdentity ?? ''} ${source.name} ${source.issuer ?? ''}',
  );
  // Older local records may retain a provider's display name instead of its
  // canonical key. Resolve it for presentation without changing stored data.
  final stored = paymentNetworkFromText(source.network);
  if (source.type == PaymentSourceType.card ||
      source.type == PaymentSourceType.debitCard) {
    if (cardPaymentNetworkLabels.containsKey(source.network)) {
      return source.network!;
    }
    if (cardPaymentNetworkLabels.containsKey(stored)) return stored!;
    return cardPaymentNetworkLabels.containsKey(named) ? named! : 'card';
  }
  if (source.type == PaymentSourceType.wallet) {
    if (walletPaymentProviderLabels.containsKey(source.network)) {
      return source.network!;
    }
    if (walletPaymentProviderLabels.containsKey(stored)) return stored!;
    return walletPaymentProviderLabels.containsKey(named) ? named! : 'wallet';
  }
  return named ?? 'other';
}

/// Presents the mark of a selected payment source without changing its data.
Widget? paymentSourceIconForId(
  Iterable<PaymentSource> sources,
  String? selectedId, {
  double size = 24,
}) {
  if (selectedId == null) return null;
  for (final source in sources) {
    if (source.id.value == selectedId) {
      return ButlerlyPaymentSourceIcon(source: source, size: size);
    }
  }
  return null;
}

/// Standard payment source plate, including verified institution artwork.
class ButlerlyPaymentSourceIcon extends StatelessWidget {
  const ButlerlyPaymentSourceIcon({
    required this.source,
    this.size = 30,
    super.key,
  });

  final PaymentSource source;
  final double size;

  @override
  Widget build(BuildContext context) {
    // Legacy wallets were sometimes stored as account-typed sources with an
    // issuer. Resolve a wallet provider from the saved network, display identity
    // or source name *before* looking up the bank. Do not infer a wallet from
    // the issuer field or change the stored account type.
    if (source.type == PaymentSourceType.account) {
      final mark = paymentMarkFor(source);
      if (walletPaymentProviderLabels.containsKey(mark)) {
        return ButlerlyPaymentMarkIcon(mark: mark, size: size);
      }
    }

    // This icon represents the payment *source*, not its card network.
    // For a named institution, prefer its verified mark or an honest bank
    // placeholder; showing Visa/Mastercard here would misidentify the issuer.
    // Card networks remain visible in their own network-specific controls.
    // Explicit wallet and cash sources use their distinct provider marks.
    if (source.type != PaymentSourceType.wallet &&
        source.type != PaymentSourceType.cash) {
      final issuer =
          issuerForName(source.issuer) ??
          (source.type == PaymentSourceType.account
              ? issuerForName(source.name)
              : null);
      if (issuer != null) {
        return ButlerlyIssuerIcon(issuer: issuer, size: size);
      }
      final customIssuer = source.issuer?.trim();
      if (customIssuer != null && customIssuer.isNotEmpty) {
        return _PaymentPlate(
          compact: false,
          mark: 'account',
          child: Icon(
            Icons.account_balance_outlined,
            size: size,
            color: ButlerlyPaymentSourceTokens.genericGold,
            semanticLabel: customIssuer,
          ),
        );
      }
    }
    return ButlerlyPaymentMarkIcon(mark: paymentMarkFor(source), size: size);
  }
}

/// Displays bundled institution artwork, with a neutral fallback for any
/// institution whose correct logo has not yet been verified.
class ButlerlyIssuerIcon extends StatelessWidget {
  const ButlerlyIssuerIcon({required this.issuer, this.size = 24, super.key});

  final IssuerInstitution issuer;
  final double size;

  @override
  Widget build(BuildContext context) {
    final path = issuer.assetPath;
    if (path == null) {
      return _PaymentPlate(
        compact: false,
        mark: 'issuer',
        child: Icon(
          Icons.account_balance_outlined,
          size: size,
          color: ButlerlyPaymentSourceTokens.genericGold,
          semanticLabel: issuer.name,
        ),
      );
    }
    return Semantics(
      label: issuer.name,
      image: true,
      child: _PaymentPlate(
        compact: false,
        mark: 'issuer',
        child: SizedBox.square(
          dimension: size,
          child: SvgPicture.asset(path, fit: BoxFit.contain),
        ),
      ),
    );
  }
}

class ButlerlyPaymentMarkIcon extends StatelessWidget {
  const ButlerlyPaymentMarkIcon({
    required this.mark,
    this.size = 30,
    this.compact = false,
    super.key,
  });

  final String mark;
  final double size;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    const svgNames = <String, String>{
      'visa': 'visa',
      'mastercard': 'mastercard',
      'discover': 'discover',
      'americanExpress': 'americanexpress',
      'jcb': 'jcb',
      'dinersClub': 'dinersclub',
      'paypal': 'paypal',
      'venmo': 'venmo',
      'applePay': 'applepay',
      'googlePay': 'googlepay',
      'alipay': 'alipay',
      'wechatPay': 'wechatpay',
    };
    final name = svgNames[mark];
    Widget symbol;
    if (name != null) {
      symbol = SvgPicture.asset(
        'assets/icons/payment_sources/$name.svg',
        fit: BoxFit.contain,
      );
    } else if (mark == 'cash') {
      symbol = Center(
        child: Text(
          r'$',
          style: TextStyle(
            fontSize: size * .75,
            height: 1,
            fontWeight: FontWeight.w700,
            color: ButlerlyPaymentSourceTokens.genericGold,
          ),
        ),
      );
    } else {
      symbol = Icon(
        switch (mark) {
          'account' => Icons.account_balance_outlined,
          'wallet' => Icons.account_balance_wallet_outlined,
          _ => Icons.credit_card_outlined,
        },
        size: size * .83,
        color: ButlerlyPaymentSourceTokens.genericGold,
      );
    }
    return _PaymentPlate(
      compact: compact,
      mark: mark,
      child: ExcludeSemantics(
        child: SizedBox.square(dimension: size, child: symbol),
      ),
    );
  }
}

/// Shared compact presentation for transaction lists and desktop tables.
class ButlerlyTransactionPaymentMark extends StatelessWidget {
  const ButlerlyTransactionPaymentMark({
    required this.mark,
    required this.size,
    super.key,
  });

  final String mark;
  final double size;

  @override
  Widget build(BuildContext context) =>
      ButlerlyPaymentMarkIcon(mark: mark, size: size, compact: true);
}

/// Shared white plate for every payment source, independent of appearance.
class _PaymentPlate extends StatelessWidget {
  const _PaymentPlate({
    required this.compact,
    required this.mark,
    required this.child,
  });

  final bool compact;
  final String mark;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final horizontal = ButlerlyPaymentSourceTokens.horizontalPadding(
      mark,
      compact: compact,
    );
    final vertical = ButlerlyPaymentSourceTokens.verticalPadding(
      mark,
      compact: compact,
    );
    // Scale the complete plate, not its individual dimensions, if a host
    // imposes tighter constraints (for example a dense form prefix).
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Container(
        key: ValueKey(
          compact
              ? 'transaction-row-card-mark-background'
              : 'payment-source-mark-background',
        ),
        width: compact
            ? ButlerlyPaymentSourceTokens.compactWidth
            : ButlerlyPaymentSourceTokens.standardWidth,
        height: compact
            ? ButlerlyPaymentSourceTokens.compactHeight
            : ButlerlyPaymentSourceTokens.standardHeight,
        decoration: BoxDecoration(
          color: ButlerlyPaymentSourceTokens.background,
          borderRadius: BorderRadius.circular(
            compact
                ? ButlerlyPaymentSourceTokens.compactRadius
                : ButlerlyPaymentSourceTokens.standardRadius,
          ),
        ),
        child: Padding(
          key: const ValueKey('payment-source-artwork-padding'),
          padding: EdgeInsets.symmetric(
            horizontal: horizontal,
            vertical: vertical,
          ),
          child: ClipRect(
            child: FittedBox(
              fit: ButlerlyPaymentSourceTokens.wideArtwork.contains(mark)
                  ? BoxFit.fitWidth
                  : BoxFit.contain,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
