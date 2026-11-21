class ApiKeys {
  static const String geoapify = String.fromEnvironment('GEOAPIFY_API_KEY');
  static const bool googleMaps = bool.fromEnvironment('WAYPOINT_GOOGLE_MAPS');
  static const bool googleRoutes = bool.fromEnvironment('WAYPOINT_GOOGLE_ROUTES');
  // Debug demonstration only. Never commit or distribute the Routes key.
  static const String googleRoutesKey = String.fromEnvironment('GOOGLE_ROUTES_API_KEY');
  static const String googleRoutesAndroidCert =
      String.fromEnvironment('GOOGLE_ROUTES_ANDROID_CERT');
}
