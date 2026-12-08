/// Production input validators for telephony, forms, and network config.
class InputValidators {
  InputValidators._();

  static final RegExp _phoneRegex = RegExp(r'^\+?[0-9]{7,15}$');
  static final RegExp _urlRegex = RegExp(
    r'^https?:\/\/(www\.)?[-a-zA-Z0-9@:%._\+~#=]{1,256}(\.[a-zA-Z0-9()]{1,6})?\b([-a-zA-Z0-9()@:%_\+.~#?&//=]*)$',
    caseSensitive: false,
  );

  /// Validates international and domestic phone numbers
  static String? validatePhoneNumber(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Recipient phone number is required';
    }
    final clean = value.replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (!_phoneRegex.hasMatch(clean)) {
      return 'Enter a valid phone number with country code (e.g. +12025550143)';
    }
    return null;
  }

  /// Validates SMS message payload
  static String? validateSmsBody(String? value, {int maxLength = 1600}) {
    if (value == null || value.trim().isEmpty) {
      return 'Message content cannot be empty';
    }
    if (value.length > maxLength) {
      return 'Message exceeds maximum allowable length ($maxLength chars)';
    }
    return null;
  }

  /// Validates gateway server endpoint URL
  static String? validateEndpointUrl(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Endpoint URL is required';
    }
    if (!_urlRegex.hasMatch(value.trim())) {
      return 'Enter a valid HTTP/HTTPS URL (e.g. https://api.gateway.internal/v1)';
    }
    return null;
  }

  /// Validates API key
  static String? validateApiKey(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'API Key is required';
    }
    if (value.trim().length < 8) {
      return 'API Key must be at least 8 characters';
    }
    return null;
  }
}
