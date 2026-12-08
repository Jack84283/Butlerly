import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:flutter/material.dart';

/// Presentation only. The caller owns the controller and validation policy.
class ButlerlyAmountField extends StatelessWidget {
  const ButlerlyAmountField({
    required this.controller,
    required this.decoration,
    required this.validator,
    this.fieldKey,
    this.style,
    this.readOnly = false,
    this.enabled,
    this.focusNode,
    super.key,
  });

  final TextEditingController controller;
  final InputDecoration decoration;
  final FormFieldValidator<String> validator;
  final Key? fieldKey;
  final TextStyle? style;
  final bool readOnly;
  final bool? enabled;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => TextFormField(
    key: fieldKey,
    controller: controller,
    decoration: decoration,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    validator: validator,
    style: style,
    readOnly: readOnly,
    enabled: enabled,
    focusNode: focusNode,
  );
}

/// Editable currency code presentation; selection policy stays with callers.
class ButlerlyCurrencyField extends StatelessWidget {
  const ButlerlyCurrencyField({
    required this.controller,
    required this.decoration,
    required this.validator,
    this.fieldKey,
    this.readOnly = false,
    this.enabled,
    this.focusNode,
    super.key,
  });

  final TextEditingController controller;
  final InputDecoration decoration;
  final FormFieldValidator<String> validator;
  final Key? fieldKey;
  final bool readOnly;
  final bool? enabled;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => TextFormField(
    key: fieldKey,
    controller: controller,
    decoration: decoration,
    textCapitalization: TextCapitalization.characters,
    validator: validator,
    readOnly: readOnly,
    enabled: enabled,
    focusNode: focusNode,
  );
}

/// The existing transaction editor composition; no parsing or state ownership.
class ButlerlyMoneyField extends StatelessWidget {
  const ButlerlyMoneyField({
    required this.amountField,
    required this.currencyField,
    super.key,
  });

  final Widget amountField;
  final Widget currencyField;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 280) {
        return Column(
          children: [
            amountField,
            const SizedBox(height: ButlerlySpacing.standard),
            currencyField,
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: amountField),
          const SizedBox(width: ButlerlySpacing.compact),
          SizedBox(width: 112, child: currencyField),
        ],
      );
    },
  );
}
