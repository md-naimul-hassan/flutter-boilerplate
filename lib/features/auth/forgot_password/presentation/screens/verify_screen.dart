import 'package:material_ui/material_ui.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:pin_code_fields/pin_code_fields.dart';

import '../../../../../app/constants/app_colors.dart';
import '../../../../../app/constants/app_string.dart';
import '../../../../../app/di.dart';
import '../../../../../app/enum.dart';
import '../../../../../app/router.dart';
import '../../../../../core/component/button/common_button.dart';
import '../../../../../core/component/text/common_text.dart';
import '../../../../../core/utils/app_snackbar.dart';
import '../bloc/forgot_password_bloc.dart';

class VerifyScreen extends StatefulWidget {
  const VerifyScreen({super.key});

  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otpController = TextEditingController();
  late final _pinController = PinInputController(
    textController: _otpController,
  );

  @override
  void dispose() {
    _pinController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  void _onVerifyChanged(BuildContext context, ForgotPasswordState state) {
    if (state.verifyStatus == ApiStatus.success) {
      AppNavigator.push(AppRoutes.createPassword);
    } else if (state.verifyStatus == ApiStatus.failure) {
      AppSnackbar.error(message: state.message);
    }
  }

  void _onResendChanged(BuildContext context, ForgotPasswordState state) {
    if (state.resendStatus == ApiStatus.success) {
      AppSnackbar.success(title: 'Success', message: state.message);
    } else if (state.resendStatus == ApiStatus.failure) {
      AppSnackbar.error(message: state.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: sl<ForgotPasswordBloc>(),
      child: Scaffold(
        appBar: AppBar(
          title: const CommonText(
            text: AppString.forgotPassword,
            fontWeight: .w700,
            fontSize: 24,
          ),
        ),
        body: MultiBlocListener(
          listeners: [
            BlocListener<ForgotPasswordBloc, ForgotPasswordState>(
              listenWhen: (prev, curr) =>
                  prev.verifyStatus != curr.verifyStatus,
              listener: _onVerifyChanged,
            ),
            BlocListener<ForgotPasswordBloc, ForgotPasswordState>(
              listenWhen: (prev, curr) =>
                  prev.resendStatus != curr.resendStatus,
              listener: _onResendChanged,
            ),
          ],
          child: BlocBuilder<ForgotPasswordBloc, ForgotPasswordState>(
            builder: (context, state) => SingleChildScrollView(
              padding: .symmetric(vertical: 24.h, horizontal: 20.w),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    CommonText(
                      text: '${AppString.codeHasBeenSendTo} ${state.email}',
                      fontSize: 18,
                      top: 100,
                      bottom: 60,
                    ),
                    MaterialPinFormField(
                      pinController: _pinController,
                      length: 6,
                      autoFocus: true,
                      validator: (value) {
                        if (value != null && value.length == 6) return null;
                        return AppString.otpIsInValid;
                      },
                      theme: MaterialPinTheme(
                        borderRadius: BorderRadius.circular(8),
                        cellSize: Size(60.w, 60.h),
                        borderWidth: 0.5.w,
                        focusedBorderWidth: 0.5.w,
                        cursorColor: AppColors.black,
                        borderColor: AppColors.black,
                        focusedBorderColor: AppColors.primaryColor,
                        filledBorderColor: AppColors.primaryColor,
                        fillColor: AppColors.transparent,
                        focusedFillColor: AppColors.transparent,
                        filledFillColor: AppColors.transparent,
                      ),
                      onCompleted: (value) {
                        context.read<ForgotPasswordBloc>().add(
                          ForgotVerifyOtpRequested(_otpController.text.trim()),
                        );
                      },
                      onSubmitted: (value) {
                        if (value.length == 6) {
                          context.read<ForgotPasswordBloc>().add(
                            ForgotVerifyOtpRequested(
                              _otpController.text.trim(),
                            ),
                          );
                        }
                      },
                    ),
                    TextButton(
                      onPressed: state.canResendOtp
                          ? () => context.read<ForgotPasswordBloc>().add(
                              const ForgotResendOtpRequested(),
                            )
                          : null,
                      child: CommonText(
                        text: state.canResendOtp
                            ? AppString.resendCode
                            : '${AppString.resendCodeIn} ${state.timerText}',
                        fontSize: 18,
                        top: 60,
                        bottom: 100,
                      ),
                    ),
                    CommonButton(
                      titleText: AppString.verify,
                      isLoading: state.verifyStatus == ApiStatus.loading,
                      onTap: () {
                        if (_formKey.currentState!.validate()) {
                          context.read<ForgotPasswordBloc>().add(
                            ForgotVerifyOtpRequested(
                              _otpController.text.trim(),
                            ),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
