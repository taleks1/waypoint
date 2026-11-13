class ApiKeys {
  static const String geoapify = String.fromEnvironment('GEOAPIFY_API_KEY');
  // Public HTTPS URL only. The Resend secret belongs in the Worker.
  static const String expenseEmailEndpoint = String.fromEnvironment('EXPENSE_EMAIL_ENDPOINT');
}
