/// Web / non-IO fallback: assumes browser connectivity when launching external
/// HTTPS links; failures still fall back to the in-app copy.
Future<bool> isHostReachable(String host) async => true;
