import 'dart:convert';

/// Reads the expiry of JSON Web Tokens without verifying the signature.
///
/// The signature is verified by the server; the client only uses `exp` to
/// avoid treating an expired session as logged in.
class TokenHelper {
  TokenHelper._();

  /// Tokens that expire within this window are treated as already expired, so
  /// a request is not sent with a token that dies in flight.
  static const Duration clockSkew = Duration(seconds: 30);

  /// Returns the `exp` claim of [token], or `null` when [token] is not a JWT
  /// or has no numeric `exp` claim.
  static DateTime? expiry(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final payload = utf8.decode(
        base64Url.decode(base64Url.normalize(parts[1])),
      );
      final claims = jsonDecode(payload);
      if (claims is! Map<String, dynamic>) return null;
      final exp = claims['exp'];
      if (exp is! num) return null;
      return DateTime.fromMillisecondsSinceEpoch(
        (exp * 1000).toInt(),
        isUtc: true,
      );
    } catch (_) {
      return null;
    }
  }

  /// `true` only for a well-formed JWT whose `exp` is still in the future.
  static bool isValidJwt(String token, {DateTime? now}) {
    final exp = expiry(token);
    if (exp == null) return false;
    final current = (now ?? DateTime.now()).toUtc();
    return exp.isAfter(current.add(clockSkew));
  }

  /// Like [isValidJwt], but an opaque (non-JWT) token is accepted when
  /// non-empty because only the server can judge it. A JWT-shaped token must
  /// still be unexpired.
  static bool isUsable(String token, {DateTime? now}) {
    if (token.isEmpty) return false;
    if (token.split('.').length != 3) return true;
    return isValidJwt(token, now: now);
  }
}
