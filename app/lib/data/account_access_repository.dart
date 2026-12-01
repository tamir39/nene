class AccountAccessException implements Exception {
  const AccountAccessException();
}

class AccountAccessChangeUncertain implements Exception {
  const AccountAccessChangeUncertain();
}

class AccountAccessTotpRequired implements Exception {
  const AccountAccessTotpRequired();
}

abstract interface class AccountAccessRepository {
  Future<void> requestActivationCode(String email);
  Future<void> requestPasswordResetCode(String email);
  Future<bool> activateWithCode({
    required String email,
    required String code,
    required String newPassword,
  });
  Future<bool> resetPasswordWithCode({
    required String email,
    required String code,
    required String newPassword,
  });
  Future<bool> changePassword({
    required String email,
    required String currentPassword,
    required String newPassword,
    String? authenticatorCode,
  });
}
