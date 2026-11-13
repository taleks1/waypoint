/// Preferences control in-app alerts on the free Firebase plan.
bool notificationEnabled(Map<String, dynamic>? data, String category) {
  final settings = data?['notifications'] as Map? ?? {};
  return settings['enabled'] != false && settings[category] != false;
}
