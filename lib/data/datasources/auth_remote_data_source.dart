import '../../core/constants/network_settings.dart';
import '../../core/network/api_client.dart';
import '../../domain/entities/driver_registration.dart';
import '../models/auth_tokens_model.dart';

class AuthRemoteDataSource {
  const AuthRemoteDataSource(this._apiClient);

  final ApiClient _apiClient;

  Future<AuthTokensModel> login({
    required String email,
    required String password,
  }) async {
    final response = await _apiClient.post(NetworkSettings.signInPath, {
      'email': email,
      'password': password,
    }, authenticated: false);
    return AuthTokensModel.fromJson(response);
  }

  Future<AuthTokensModel> loginWithGoogle({required String idToken}) async {
    final response = await _apiClient.post(NetworkSettings.googleSignInPath, {
      'idToken': idToken,
    }, authenticated: false);
    return AuthTokensModel.fromJson(response);
  }

  Future<void> linkGoogleAccount({
    required String idToken,
    required String email,
  }) async {
    await _apiClient.post(NetworkSettings.linkGooglePath, {
      'idToken': idToken,
      'email': email,
    });
  }

  Future<void> otpSend({required String contactNumber}) async {
    await _apiClient.post(NetworkSettings.otpSendPath, {
      'm_number': contactNumber,
    }, authenticated: false);
  }

  Future<void> otpVerifySignup({
    required String contactNumber,
    required String otpCode,
  }) async {
    await _apiClient.post(NetworkSettings.otpVerificationSignupPath, {
      'm_number': contactNumber,
      'otp_code': otpCode,
    }, authenticated: false);
  }

  Future<AuthTokensModel> signup(DriverRegistration registration) async {
    final response = await _apiClient.post(
      NetworkSettings.driverRegistrationPath,
      registration.toJson(),
      authenticated: false,
    );
    return AuthTokensModel.fromJson(response);
  }

  Future<int> otpForgotPasswordOtpSend({
    String? email,
    String? contactNumber,
  }) async {
    final response = await _apiClient.post(
      NetworkSettings.forgotPasswordRequestPath,
      _resetIdentity(email: email, contactNumber: contactNumber),
      authenticated: false,
    );
    return (response['resend_after_seconds'] as num?)?.toInt() ?? 30;
  }

  Future<String> verifyForgotPasswordOtp({
    String? email,
    String? contactNumber,
    required String otpCode,
  }) async {
    final response = await _apiClient.post(
      NetworkSettings.forgotPasswordVerifyPath,
      {
        ..._resetIdentity(email: email, contactNumber: contactNumber),
        'otp_code': otpCode,
      },
      authenticated: false,
    );
    return response['reset_token'] as String;
  }

  Future<AuthTokensModel> refresh({required String refreshToken}) async {
    final response = await _apiClient.post(
      NetworkSettings.refreshPath,
      {},
      authenticated: false,
      refreshToken: refreshToken,
    );
    return AuthTokensModel.fromJson(response);
  }

  Future<void> logout() async {
    await _apiClient.post(NetworkSettings.logoutPath, {});
  }

  Future<void> resetPassword({
    required String resetToken,
    required String newPassword,
  }) async {
    await _apiClient.post(NetworkSettings.forgotPasswordResetPath, {
      'reset_token': resetToken,
      'new_password': newPassword,
    }, authenticated: false);
  }

  Map<String, dynamic> _resetIdentity({String? email, String? contactNumber}) {
    if (email != null) return {'email': email};
    if (contactNumber != null) return {'m_number': contactNumber};
    throw ArgumentError('An email or contact number is required.');
  }
}
