import 'package:material_ui/material_ui.dart';
import 'package:flutter/material.dart' as sdk;
import 'package:intl_phone_field/countries.dart';
import 'package:intl_phone_field/intl_phone_field.dart';

import '../../../app/constants/app_colors.dart';
import '../../../app/constants/app_string.dart';

class CommonPhoneNumberTextFiled extends StatelessWidget {
  const CommonPhoneNumberTextFiled({
    super.key,
    required this.controller,
    required this.countryChange,
  });

  final TextEditingController controller;
  final Function(Country value) countryChange;

  @override
  Widget build(BuildContext context) {
    return IntlPhoneField(
      controller: controller,
      onCountryChanged: countryChange,
      decoration:  const sdk.InputDecoration(
        hintText: AppString.phoneNumber,
        fillColor: AppColors.filledColor,
        filled: true,
        disabledBorder: sdk.OutlineInputBorder(
          borderSide: .none,
          borderRadius: .all(.circular(8)),
        ),
        enabledBorder: sdk.OutlineInputBorder(
          borderSide: .none,
          borderRadius: .all(.circular(8)),
        ),
        focusedBorder: sdk.OutlineInputBorder(
          borderSide: .none,
          borderRadius: .all(.circular(8)),
        ),
        errorBorder: sdk.OutlineInputBorder(
          borderSide: .none,
          borderRadius: .all(.circular(8)),
        ),
        focusedErrorBorder: sdk.OutlineInputBorder(
          borderSide: .none,
          borderRadius: .all(.circular(8)),
        ),
        border: sdk.OutlineInputBorder(
          borderSide: .none,
          borderRadius: .all(.circular(8)),
        ),
      ),
      initialCountryCode: 'BD',
    );
  }
}
