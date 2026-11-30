import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../app/di.dart';
import '../../../../app/constants/app_string.dart';
import '../../../../app/enum.dart';
import '../../../../core/component/other_widgets/common_loader.dart';
import '../../../../core/component/screen/error_screen.dart';
import '../../../../core/component/text/common_text.dart';
import '../bloc/privacy_policy_bloc.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) =>
          sl<PrivacyPolicyBloc>()..add(const PrivacyPolicyRequested()),
      child: Scaffold(
        appBar: AppBar(
          title: const CommonText(
            text: AppString.privacyPolicy,
            fontSize: 20,
            fontWeight: .w600,
          ),
        ),
        body: BlocBuilder<PrivacyPolicyBloc, PrivacyPolicyState>(
          builder: (context, state) => switch (state.status) {
            ApiStatus.initial => const SizedBox.shrink(),
            ApiStatus.loading => const CommonLoader(),
            ApiStatus.failure => ErrorScreen(
              onTap: () => context.read<PrivacyPolicyBloc>().add(
                const PrivacyPolicyRequested(),
              ),
            ),
            ApiStatus.success => SingleChildScrollView(
              padding: .symmetric(vertical: 24.h, horizontal: 20.w),
              child: HtmlWidget(
                state.data.content,
                // Links in remote HTML are never opened. If link support is
                // added later, allow only `https` and `mailto` schemes here.
                onTapUrl: (_) => true,
              ),
            ),
          },
        ),
      ),
    );
  }
}
