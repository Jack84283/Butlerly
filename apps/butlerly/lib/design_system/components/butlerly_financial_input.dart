import 'package:butlerly/app/session/app_lock_workspace.dart';
import 'package:butlerly/design_system/tokens/butlerly_tokens.dart';
import 'package:butlerly/design_system/tokens/butlerly_typography.dart';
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
    inputFormatters: AppLockWorkspace.textInputFormatters(context),
    key: fieldKey,
    controller: controller,
    decoration: decoration,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    validator: validator,
    style: ButlerlyTypography.formValue(
      style ?? Theme.of(context).textTheme.bodyLarge ?? const TextStyle(),
      financial: true,
    ),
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
    inputFormatters: AppLockWorkspace.textInputFormatters(context),
    key: fieldKey,
    controller: controller,
    decoration: decoration,
    style: ButlerlyTypography.formValue(
      Theme.of(context).textTheme.bodyLarge ?? const TextStyle(),
    ),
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
      // Preserve normal geometry; reserve more room for scaled labels and
      // editable values instead of squeezing them into fixed-width fields.
      final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final scale = textScale > 1 ? textScale : 1.0;
      final currencyWidth = 112.0 * scale;
      if (constraints.maxWidth < 280 * scale) {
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
          SizedBox(width: currencyWidth, child: currencyField),
        ],
      );
    },
  );
}
