/// One account-wide switch for all in-app alerts. Older category settings
/// are intentionally ignored so enabling notifications enables every alert.
bool notificationEnabled(Map<String, dynamic>? data) {
  final settings = data?['notifications'] as Map? ?? {};
  return settings['enabled'] != false;
}
