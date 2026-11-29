import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../utils/utils.dart';

/// Google sign-in for desktop (Windows/Linux), where the `google_sign_in`
/// plugin has no implementation.
///
/// Uses Google's "installed app" OAuth flow: opens the consent page in the
/// user's browser, receives the authorization code on a temporary loopback
/// server (`http://127.0.0.1:<random port>`), and exchanges it — with PKCE —
/// for tokens that Firebase accepts via `GoogleAuthProvider.credential`.
///
/// Requires a **Desktop app** OAuth client from Google Cloud Console, supplied
/// through `.env` as `GOOGLE_DESKTOP_CLIENT_ID` / `GOOGLE_DESKTOP_CLIENT_SECRET`.
/// (Google documents the desktop client secret as non-confidential.)
class GoogleDesktopAuthService {
  GoogleDesktopAuthService._();
  static final instance = GoogleDesktopAuthService._();

  static const _authEndpoint = 'https://accounts.google.com/o/oauth2/v2/auth';
  static const _tokenEndpoint = 'https://oauth2.googleapis.com/token';
  static const _timeout = Duration(minutes: 3);

  /// Runs the browser flow. Returns `null` if the user cancels or never
  /// finishes within [_timeout]; throws a [Failure] on configuration or
  /// token-exchange errors.
  Future<({String idToken, String accessToken})?> authenticate() async {
    final clientId = dotenv.maybeGet('GOOGLE_DESKTOP_CLIENT_ID') ?? '';
    final clientSecret = dotenv.maybeGet('GOOGLE_DESKTOP_CLIENT_SECRET') ?? '';
    if (clientId.isEmpty || clientSecret.isEmpty) {
      throw const ServerFailure(
        'Google sign-in is not configured for desktop. '
        'Set GOOGLE_DESKTOP_CLIENT_ID and GOOGLE_DESKTOP_CLIENT_SECRET in .env.',
      );
    }

    final verifier = _randomString(64);
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');
    final state = _randomString(24);

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    try {
      final redirectUri = 'http://127.0.0.1:${server.port}';
      final authUrl = Uri.parse(_authEndpoint).replace(queryParameters: {
        'client_id': clientId,
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'scope': 'openid email profile',
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'state': state,
        'prompt': 'select_account',
      });

      final launched =
          await launchUrl(authUrl, mode: LaunchMode.externalApplication);
      if (!launched) {
        throw const ServerFailure('Could not open the browser for Google sign-in.');
      }

      final code = await _waitForCode(server, state).timeout(
        _timeout,
        onTimeout: () => null,
      );
      if (code == null) return null;

      final response = await AppConfig.dio.post<Map<String, dynamic>>(
        _tokenEndpoint,
        data: {
          'client_id': clientId,
          'client_secret': clientSecret,
          'code': code,
          'code_verifier': verifier,
          'grant_type': 'authorization_code',
          'redirect_uri': redirectUri,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );

      final idToken = response.data?['id_token'] as String?;
      final accessToken = response.data?['access_token'] as String?;
      if (idToken == null || accessToken == null) {
        throw const ServerFailure('Google did not return sign-in tokens.');
      }
      return (idToken: idToken, accessToken: accessToken);
    } finally {
      await server.close(force: true);
    }
  }

  /// Waits for Google's redirect. Ignores stray requests (e.g. favicon) and
  /// returns the code, or `null` when the user denied access.
  Future<String?> _waitForCode(HttpServer server, String expectedState) async {
    await for (final request in server) {
      final params = request.uri.queryParameters;
      final hasResult =
          params.containsKey('code') || params.containsKey('error');
      if (!hasResult) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        continue;
      }

      final ok = params['state'] == expectedState && params['code'] != null;
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.html
        ..write(_resultPage(success: ok));
      await request.response.close();

      if (params['state'] != expectedState) {
        throw const ServerFailure('Google sign-in failed: state mismatch.');
      }
      return params['code']; // null when the user cancelled (error=access_denied)
    }
    return null;
  }

  String _resultPage({required bool success}) {
    final message = success
        ? 'Signed in. You can close this tab and return to Memorial Keeper.'
        : 'Sign-in was cancelled. You can close this tab.';
    return '<!doctype html><html><head><meta charset="utf-8">'
        '<title>Memorial Keeper</title></head>'
        '<body style="font-family:sans-serif;text-align:center;padding-top:15vh">'
        '<h2>Memorial Keeper</h2><p>$message</p></body></html>';
  }

  String _randomString(int length) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final rnd = Random.secure();
    return List.generate(length, (_) => chars[rnd.nextInt(chars.length)]).join();
  }
}
