class ApiEndPoint {
  ApiEndPoint._();

  /// Single source of truth for every backend host (REST, images, socket).
  static const baseUrl = 'https://api.naimulhassan.me';
  static const imageUrl = 'https://api.naimulhassan.me';
  static const socketUrl = 'https://api.naimulhassan.me';

  /// Host the access token may be sent to. Requests to any other host never
  /// receive the `Authorization` header.
  static final String apiHost = Uri.parse(baseUrl).host;

  /// Hosts the app may load remote images from.
  static final Set<String> trustedImageHosts = {Uri.parse(imageUrl).host};

  static const signUp = 'user';
  static const verifyEmail = 'auth/verify-email';
  static const resendOtp = 'auth/resend-otp';
  static const signIn = 'auth/login';
  static const forgotPassword = 'auth/forgot-password';
  static const resetPassword = 'auth/reset-password';
  static const changePassword = 'auth/change-password';
  static const refreshToken = 'auth/refresh-token';
  static const logout = 'auth/logout';
  static const user = 'users';
  static const notifications = 'notifications';
  static const privacyPolicies = 'privacy-policies';
  static const termsOfServices = 'terms-and-conditions';
  static const chats = 'chats';
  static const messages = 'messages';

  /// Endpoints whose request or response bodies carry credentials and must
  /// never be printed by the debug HTTP logger.
  static const sensitivePaths = {
    signUp,
    verifyEmail,
    resendOtp,
    signIn,
    forgotPassword,
    resetPassword,
    changePassword,
    refreshToken,
    logout,
    user,
  };
}
