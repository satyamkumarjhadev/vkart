String? sanitizeImageUrl(String? value) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) return null;

  final uri = Uri.tryParse(trimmed);
  if (uri == null) return null;

  final hasHttpScheme =
      uri.hasScheme && ['http', 'https'].contains(uri.scheme.toLowerCase());
  final hasHost = uri.host.trim().isNotEmpty;

  if (!hasHttpScheme || !hasHost) return null;

  return uri.toString();
}

List<String> validImageUrls(Iterable<String>? values) {
  if (values == null) return const [];

  return values
      .map(sanitizeImageUrl)
      .whereType<String>()
      .toList(growable: false);
}
