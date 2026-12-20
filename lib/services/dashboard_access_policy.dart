bool canOpenHumLiveDashboard({
  required String role,
  required bool isStreamerAccount,
}) {
  if (role == 'Super Owner' || role == 'Agency Owner') return true;
  return role == 'User' && isStreamerAccount;
}
