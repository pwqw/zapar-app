import 'dart:convert';

import 'package:app/exceptions/exceptions.dart';
import 'package:app/utils/preferences.dart' as preferences;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as Http;

enum HttpMethod { get, post, patch, put, delete }

/// A place for the app to surface API failures without logging credentials.
typedef ApiLogSink = void Function(String message,
    {Object? error, StackTrace? stackTrace});

/// Sink for network and decoding failures. Messages never include headers,
/// tokens or request bodies.
ApiLogSink? apiLogSink;

/// Called when the API rejects a mutation because terms or privacy have not
/// been accepted. The handler opens the consent gate; it never logs the body.
void Function()? onConsentRequired;

/// Called when the server reports that an account-less session expired. The
/// handler clears the local session and returns to login; it never logs the
/// response body.
void Function()? onAnonymousSessionExpired;

/// The HTTP client used by [request] and the per-method helpers below.
/// Production code uses a single shared [Http.Client]. Tests can swap
/// in their own client (typically a `MockClient` from
/// `package:http/testing.dart`) via [setHttpClientForTesting].
Http.Client _client = Http.Client();

/// Replace the HTTP client used by [request]. Test-only.
@visibleForTesting
void setHttpClientForTesting(Http.Client client) => _client = client;

/// Reset the HTTP client to a fresh default. Test-only — call from
/// `tearDown` so the override doesn't leak across tests.
@visibleForTesting
void resetHttpClientForTesting() => _client = Http.Client();

Future<dynamic> request(
  HttpMethod method,
  String path, {
  Object data = const {},
  bool authenticated = true,
}) async {
  late Http.Response response;

  Uri uri = Uri.parse('${preferences.apiBaseUrl}/$path');

  const jsonMime = 'application/json';
  Map<String, String> headers = {
    'Content-Type': jsonMime,
    'Accept': jsonMime,
    'X-Api-Version': preferences.apiVersion,
    if (authenticated && preferences.apiToken != null)
      'Authorization': 'Bearer ${preferences.apiToken}',
  };

  try {
    switch (method) {
      case HttpMethod.get:
        response = await _client.get(uri, headers: headers);
        break;
      case HttpMethod.post:
        response = await _client.post(
          uri,
          headers: headers,
          body: json.encode(data),
        );
        break;
      case HttpMethod.patch:
        response = await _client.patch(
          uri,
          headers: headers,
          body: json.encode(data),
        );
        break;
      case HttpMethod.put:
        response = await _client.put(
          uri,
          headers: headers,
          body: json.encode(data),
        );
        break;
      case HttpMethod.delete:
        response = await _client.delete(
          uri,
          headers: headers,
          body: json.encode(data),
        );
        break;
      default:
        throw ArgumentError.value(method);
    }
  } catch (error, stackTrace) {
    apiLogSink?.call(
      '${method.name.toUpperCase()} request failed',
      error: error,
      stackTrace: stackTrace,
    );
    rethrow;
  }

  if (response.statusCode >= 200 && response.statusCode < 300) {
    if (response.body.trim().isEmpty) return null;

    try {
      return json.decode(response.body);
    } catch (error, stackTrace) {
      apiLogSink?.call(
        'Failed to decode API response',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  if (response.statusCode == 403) {
    _notifyConsentRequired(response.body);
  }

  if (response.statusCode == 401) {
    _notifyAnonymousSessionExpired(response.body);
  }

  throw HttpResponseException.fromResponse(response);
}

void _notifyConsentRequired(String body) {
  try {
    final decoded = json.decode(body);
    if (decoded is Map && decoded['code'] == 'consent_required') {
      onConsentRequired?.call();
    }
  } catch (_) {
    // A non-JSON 403 is an ordinary authorization failure.
  }
}

void _notifyAnonymousSessionExpired(String body) {
  try {
    final decoded = json.decode(body);
    if (decoded is Map && decoded['code'] == 'anonymous_session_expired') {
      onAnonymousSessionExpired?.call();
    }
  } catch (_) {
    // A non-JSON 401 is an ordinary authentication failure.
  }
}

Future<dynamic> get(String path, {bool authenticated = true}) async =>
    request(HttpMethod.get, path, authenticated: authenticated);

Future<dynamic> post(
  String path, {
  Object data = const {},
  bool authenticated = true,
}) async =>
    request(HttpMethod.post, path, data: data, authenticated: authenticated);

Future<dynamic> patch(
  String path, {
  Object data = const {},
  bool authenticated = true,
}) async =>
    request(HttpMethod.patch, path, data: data, authenticated: authenticated);

Future<dynamic> put(
  String path, {
  Object data = const {},
  bool authenticated = true,
}) async =>
    request(HttpMethod.put, path, data: data, authenticated: authenticated);

Future<dynamic> delete(
  String path, {
  Object data = const {},
  bool authenticated = true,
}) async =>
    request(HttpMethod.delete, path, data: data, authenticated: authenticated);
