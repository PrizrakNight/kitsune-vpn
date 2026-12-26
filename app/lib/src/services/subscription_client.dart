import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Contents of a subscription and what its provider tells about it.
class SubscriptionData {
  const SubscriptionData({required this.body, this.title, this.intervalHours, this.used, this.total, this.expires});

  /// Reads the headers that providers send along with the list.
  factory SubscriptionData.parse(String body, String? Function(String header) header) {
    final info = <String, int>{};
    for (final part in (header('subscription-userinfo') ?? '').split(';')) {
      final pair = part.split('=');
      final value = pair.length == 2 ? num.tryParse(pair[1].trim()) : null;
      if (value != null) info[pair[0].trim()] = value.toInt();
    }
    final expires = info['expire'] ?? 0;
    return SubscriptionData(
      body: body,
      title: _title(header('profile-title')),
      intervalHours: int.tryParse(header('profile-update-interval') ?? ''),
      used: info.isEmpty ? null : (info['upload'] ?? 0) + (info['download'] ?? 0),
      total: info['total'],
      expires: expires > 0 ? DateTime.fromMillisecondsSinceEpoch(expires * 1000) : null,
    );
  }

  final String body;
  final String? title;
  final int? intervalHours;
  final int? used;
  final int? total;
  final DateTime? expires;

  static String? _title(String? value) {
    if (value == null || !value.startsWith('base64:')) return value;
    try {
      return utf8.decode(base64.decode(base64.normalize(value.substring(7).trim())));
    } on FormatException {
      return null;
    }
  }
}

/// Downloads subscriptions.
class SubscriptionClient {
  const SubscriptionClient();

  static const Duration _timeout = Duration(seconds: 20);
  static const int _maxBytes = 10 << 20;

  /// Whether [url] may be fetched: subscriptions carry credentials, so they need HTTPS.
  static bool isAllowed(String url) {
    final uri = Uri.tryParse(url);
    return uri != null && uri.isScheme('https') && uri.host.isNotEmpty;
  }

  /// Throws an [IOException] or a [FormatException] if the list cannot be read.
  Future<SubscriptionData> fetch(String url) async {
    final client = HttpClient()
      ..connectionTimeout = _timeout
      ..userAgent = 'Kitsune';
    try {
      return await _fetch(
        client,
        Uri.parse(url),
      ).timeout(_timeout * 2, onTimeout: () => throw const SocketException('The server does not respond'));
    } finally {
      client.close(force: true);
    }
  }

  Future<SubscriptionData> _fetch(HttpClient client, Uri url) async {
    final response = await (await client.getUrl(url)).close();
    if (response.redirects.any((r) => r.location.isScheme('http'))) {
      throw const HttpException('The subscription redirects to an unprotected address');
    }
    if (response.statusCode != HttpStatus.ok) throw HttpException('HTTP ${response.statusCode}');
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      bytes.add(chunk);
      if (bytes.length > _maxBytes) throw const HttpException('The subscription is too large');
    }
    return SubscriptionData.parse(utf8.decode(bytes.takeBytes(), allowMalformed: true), response.headers.value);
  }
}
