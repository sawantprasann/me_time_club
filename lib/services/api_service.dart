// ignore_for_file: avoid_print

import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import '../models/gentle_read.dart';
import '../models/user_profile.dart';
import '../models/circle_response.dart';

/// Returns the MIME MediaType for an image path based on its extension.
/// Defaults to image/jpeg when unknown — ensures Rails ALLOWED_TYPES passes.
MediaType _imageMediaType(String path) {
  final ext = path.split('.').last.toLowerCase();
  switch (ext) {
    case 'png':
      return MediaType('image', 'png');
    case 'webp':
      return MediaType('image', 'webp');
    case 'gif':
      return MediaType('image', 'gif');
    default:
      return MediaType(
        'image',
        'jpeg',
      ); // jpg, jpeg, heic (converted by picker)
  }
}

class ApiException implements Exception {
  final String message;
  final String? code;
  ApiException(this.message, {this.code});

  @override
  String toString() => message;
}

class FirebaseLoginResult {
  final UserProfile user;
  final bool profileComplete;

  const FirebaseLoginResult({
    required this.user,
    required this.profileComplete,
  });
}

class SessionExpiredException extends ApiException {
  SessionExpiredException()
    : super('Your session has expired. Please sign in again.');
}

/// Keeps the server's authorization error distinct from ordinary API failures.
class UnauthorizedException extends SessionExpiredException {}

/// Covers both JSON requests and multipart uploads with the same session check.
class _SessionClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final client = http.Client();
    try {
      final response = await client.send(request);
      if (response.statusCode == 401) {
        try {
          await response.stream.drain<void>();
        } catch (_) {}
        final authorization = request.headers['Authorization'] ?? '';
        final token =
            authorization.startsWith('Bearer ')
                ? authorization.substring(7)
                : '';
        ApiService.notifyUnauthorized(token);
        throw UnauthorizedException();
      }
      return http.StreamedResponse(
        _closeAfterReading(response.stream, client),
        response.statusCode,
        contentLength: response.contentLength,
        request: response.request,
        headers: response.headers,
        isRedirect: response.isRedirect,
        persistentConnection: response.persistentConnection,
        reasonPhrase: response.reasonPhrase,
      );
    } catch (_) {
      client.close();
      rethrow;
    }
  }

  Stream<List<int>> _closeAfterReading(
    Stream<List<int>> stream,
    http.Client client,
  ) async* {
    try {
      yield* stream;
    } finally {
      client.close();
    }
  }
}

class ApiService {
  /// Server origin. Change this when the host changes; every API and media URL uses it.
  static const String serverHost = 'https://api.momtimeclub.com';

  /// Versioned API root (`/api/v1/...`).
  static const String apiBase = '$serverHost/api/v1';

  /// Auth routes (`register`, `login`, `logout`).
  static const String baseUrl = '$apiBase/auth';

  /// Authenticated calls go through this client so a 401 ends the local session.
  /// Login, register, and logout stay on the default client: a 401 there is not an expired session.
  static final http.Client _client = _SessionClient();

  static void Function()? onUnauthorized;
  static bool _unauthorizedNotified = false;

  static final _sessionExpired = StreamController<String>.broadcast();

  /// Include the token so a late response cannot sign out a newer session.
  static Stream<String> get sessionExpired => _sessionExpired.stream;

  static void notifyUnauthorized(String token) {
    _sessionExpired.add(token);
    if (_unauthorizedNotified) return;
    _unauthorizedNotified = true;
    final callback = onUnauthorized;
    if (callback == null) return;
    Future.microtask(callback);
  }

  static void resetUnauthorizedLatch() {
    _unauthorizedNotified = false;
  }

  /// Performs user registration.
  /// Throws ApiException if the request fails.
  static Future<UserProfile> register({
    required Map<String, dynamic> userParams,
  }) async {
    final url = '$baseUrl/register';
    final requestBody = {'user': userParams};

    print('[API REQUEST] POST $url');
    print('[API REQUEST BODY] ${jsonEncode(requestBody)}');

    try {
      final response = await http.post(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(requestBody),
      );

      print('[API RESPONSE] ${response.statusCode} POST $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);

      if (response.statusCode == 200 || response.statusCode == 201) {
        String? token;
        final authHeader =
            response.headers['Authorization'] ??
            response.headers['authorization'];
        if (authHeader != null && authHeader.startsWith('Bearer ')) {
          token = authHeader.substring(7).trim();
        }
        if (token == null || token.isEmpty) {
          token = decoded['token'] as String?;
        }
        if (token == null) {
          throw ApiException('No token returned in response.');
        }
        final userJson = decoded['user'] as Map<String, dynamic>;

        // Map backend fields to UserProfile model
        return UserProfile.fromJson({...userJson, 'token': token});
      } else if (response.statusCode == 422) {
        final errors = decoded['errors'] as List<dynamic>?;
        if (errors != null && errors.isNotEmpty) {
          throw ApiException(errors.join(', '));
        }
        throw ApiException('Registration failed: Unprocessable entity.');
      } else {
        final errorMsg =
            decoded['error'] as String? ??
            'An unexpected error occurred during registration.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Performs user login.
  /// Throws ApiException if the request fails.
  static Future<UserProfile> login({
    required String email,
    required String password,
  }) async {
    final url = '$baseUrl/login';
    final requestBody = {
      'user': {'email': email.trim(), 'password': password},
    };

    print('[API REQUEST] POST $url');
    print('[API REQUEST BODY] ${jsonEncode(requestBody)}');

    try {
      final response = await http.post(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(requestBody),
      );

      print('[API RESPONSE] ${response.statusCode} POST $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);

      if (response.statusCode == 200) {
        String? token;
        final authHeader =
            response.headers['Authorization'] ??
            response.headers['authorization'];
        if (authHeader != null && authHeader.startsWith('Bearer ')) {
          token = authHeader.substring(7).trim();
        }
        if (token == null || token.isEmpty) {
          token = decoded['token'] as String?;
        }
        if (token == null) {
          throw ApiException('No token returned in response.');
        }
        final userJson = decoded['user'] as Map<String, dynamic>;

        return UserProfile.fromJson({...userJson, 'token': token});
      } else if (response.statusCode == 401) {
        throw ApiException(
          decoded['error'] as String? ?? 'Invalid credentials.',
        );
      } else {
        final errorMsg =
            decoded['error'] as String? ??
            'An unexpected error occurred during login.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Asks the server to email a password reset link.
  /// Returns the server's message, which is the same whether or not the
  /// email has an account.
  static Future<String> requestPasswordReset({required String email}) async {
    final url = '$baseUrl/password';
    final address = email.trim();
    try {
      final response = await http
          .post(
            Uri.parse(url),
            headers: {
              'accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'user': {'email': address},
            }),
          )
          .timeout(const Duration(seconds: 20));
      print('[API RESPONSE] ${response.statusCode} POST $url');

      final decoded = jsonDecode(response.body);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded['message'] as String? ??
            "If that email has an account, we've sent a link to reset the password.";
      }
      throw ApiException(
        decoded['error'] as String? ??
            'Could not send the link. Please try again.',
      );
    } on ApiException {
      rethrow;
    } on http.ClientException {
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Password reset: $e');
      throw ApiException('Could not send the link. Please try again.');
    }
  }

  /// Saves a new password using the token from the reset email.
  static Future<void> resetPassword({
    required String token,
    required String password,
  }) async {
    final url = '$baseUrl/password';
    try {
      final response = await http
          .patch(
            Uri.parse(url),
            headers: {
              'accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'user': {
                'reset_password_token': token,
                'password': password,
                'password_confirmation': password,
              },
            }),
          )
          .timeout(const Duration(seconds: 20));
      print('[API RESPONSE] ${response.statusCode} PATCH $url');
      if (response.statusCode >= 200 && response.statusCode < 300) return;

      final decoded = jsonDecode(response.body);
      throw ApiException(
        response.statusCode == 404
            ? 'Could not save the password. Please try again later.'
            : decoded['error'] as String? ??
                'Could not save the password. Please try again.',
      );
    } on ApiException {
      rethrow;
    } on http.ClientException {
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] New password: $e');
      throw ApiException('Could not save the password. Please try again.');
    }
  }

  /// Signs in with a Firebase ID token from Google or Apple.
  /// Throws [ApiException] with code `name_required` when Apple did not send a name.
  static Future<FirebaseLoginResult> loginWithFirebase({
    required String idToken,
    String? name,
  }) async {
    final url = '$baseUrl/firebase';
    final requestBody = <String, dynamic>{'id_token': idToken};
    if (name != null && name.trim().isNotEmpty) {
      requestBody['name'] = name.trim();
    }

    print('[API REQUEST] POST $url');

    try {
      final response = await http.post(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
        },
        body: jsonEncode(requestBody),
      );

      print('[API RESPONSE] ${response.statusCode} POST $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200) {
        String? token;
        final authHeader =
            response.headers['Authorization'] ??
            response.headers['authorization'];
        if (authHeader != null && authHeader.startsWith('Bearer ')) {
          token = authHeader.substring(7).trim();
        }
        if (token == null || token.isEmpty) {
          token = decoded['token'] as String?;
        }
        if (token == null) {
          throw ApiException('No token returned in response.');
        }
        final userJson = decoded['user'] as Map<String, dynamic>;
        return FirebaseLoginResult(
          user: UserProfile.fromJson({...userJson, 'token': token}),
          profileComplete: decoded['profile_complete'] == true,
        );
      }

      final errorMsg =
          decoded['error'] as String? ?? 'Could not sign in with that account.';
      throw ApiException(errorMsg, code: decoded['code'] as String?);
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Revokes the JWT token on the server (logout).
  static Future<void> logout({required String token}) async {
    final url = '$baseUrl/logout';
    print('[API REQUEST] DELETE $url');
    try {
      await http.delete(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
    } catch (e) {
      print('[API ERROR] logout: $e');
      // Swallow errors — local session is cleared regardless
    }
  }

  /// Permanently deletes the account and all user data from the server.
  static Future<bool> deleteAccount({required String token}) async {
    const url = '$apiBase/auth/account';
    print('[API REQUEST] DELETE $url');
    try {
      final response = await _client.delete(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      print('[API RESPONSE] ${response.statusCode} DELETE $url');
      return response.statusCode == 200;
    } catch (e) {
      print('[API ERROR] deleteAccount: $e');
      if (e is UnauthorizedException) rethrow;
      return false;
    }
  }

  /// Generates the daily page content for the user.
  /// Throws ApiException if the request fails.
  static Future<Map<String, dynamic>> generateDailyPage({
    required String token,
    required String? mood,
    required String freeText,
    required String dateKey,
  }) async {
    final url = '$apiBase/daily_pages/generate';
    final requestBody = {
      'mood': mood,
      'free_text': freeText,
      'date_key': dateKey,
    };

    print('[API REQUEST] POST $url');
    print('[API REQUEST BODY] ${jsonEncode(requestBody)}');

    try {
      final response = await _client.post(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(requestBody),
      );

      print('[API RESPONSE] ${response.statusCode} POST $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);

      if (response.statusCode == 200 || response.statusCode == 201) {
        final decodedMap = decoded as Map<String, dynamic>;

        bool fromFallback = false;
        if (decodedMap.containsKey('from_fallback')) {
          fromFallback = decodedMap['from_fallback'] as bool? ?? false;
        } else if (decodedMap.containsKey('data') &&
            decodedMap['data'] is Map<String, dynamic>) {
          fromFallback = decodedMap['data']['from_fallback'] as bool? ?? false;
        }

        final content = DailyPageContent.fromJson(decodedMap);
        return {'content': content, 'from_fallback': fromFallback};
      } else {
        final errorMsg =
            decoded['error'] as String? ??
            'An unexpected error occurred during page generation.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Submits feedback for a generated daily page.
  static Future<void> submitFeedback({
    required String token,
    required String pageId,
    required String vote, // 'up' | 'down'
    String? feedbackText,
    String? mood,
    String? openingThought,
  }) async {
    final url = '$apiBase/daily_pages/$pageId/feedback';
    final requestBody = {
      'feedback': {
        'vote': vote,
        if (feedbackText != null) 'feedback_text': feedbackText,
        if (mood != null) 'mood': mood,
        if (openingThought != null)
          'opening_thought': openingThought.substring(
            0,
            openingThought.length > 100 ? 100 : openingThought.length,
          ),
      },
    };

    print('[API REQUEST] POST $url');
    print('[API REQUEST BODY] ${jsonEncode(requestBody)}');

    try {
      final response = await _client.post(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(requestBody),
      );

      print('[API RESPONSE] ${response.statusCode} POST $url');
      print('[API RESPONSE BODY] ${response.body}');

      if (response.statusCode != 200 && response.statusCode != 201) {
        final decoded = jsonDecode(response.body);
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to submit feedback.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Fetches all tasks for the authenticated user.
  static Future<List<Map<String, dynamic>>> getTasks({
    required String token,
  }) async {
    const url = '$apiBase/tasks';

    print('[API REQUEST] GET $url');

    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('[API RESPONSE] ${response.statusCode} GET $url');
      print('[API RESPONSE BODY] ${response.body}');

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        return List<Map<String, dynamic>>.from(decoded as List);
      } else {
        final decoded = jsonDecode(response.body);
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to fetch tasks.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Fetches all tasks for a specific date.
  /// Returns a list of task maps from the server.
  static Future<List<Map<String, dynamic>>> getTasksForDate({
    required String token,
    required String dateKey,
  }) async {
    final url = '$apiBase/tasks?date_key=${Uri.encodeQueryComponent(dateKey)}';

    print('[API REQUEST] GET $url');

    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('[API RESPONSE] ${response.statusCode} GET $url');
      print('[API RESPONSE BODY] ${response.body}');

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        return List<Map<String, dynamic>>.from(decoded as List);
      } else {
        final decoded = jsonDecode(response.body);
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to fetch tasks.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Creates a new task.
  /// [dateKey] = YYYY-MM-DD — associates the task with a specific day on the server.
  static Future<Map<String, dynamic>> createTask({
    required String token,
    required String title,
    required bool completed,
    String? dateKey,
    int? categoryId,
  }) async {
    const url = '$apiBase/tasks';
    final requestBody = {
      'task': {
        'title': title,
        'completed': completed,
        if (dateKey != null) 'date_key': dateKey,
        if (categoryId != null) 'category_id': categoryId,
      },
    };

    print('[API REQUEST] POST $url');
    print('[API REQUEST BODY] ${jsonEncode(requestBody)}');

    try {
      final response = await _client.post(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(requestBody),
      );

      print('[API RESPONSE] ${response.statusCode} POST $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return decoded as Map<String, dynamic>;
      } else {
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to create task.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Gets details of a specific task.
  static Future<Map<String, dynamic>> getTask({
    required String token,
    required String taskId,
  }) async {
    final url = '$apiBase/tasks/$taskId';

    print('[API REQUEST] GET $url');

    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('[API RESPONSE] ${response.statusCode} GET $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return decoded as Map<String, dynamic>;
      } else {
        final errorMsg = decoded['error'] as String? ?? 'Failed to get task.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Deletes a specific task.
  static Future<void> deleteTask({
    required String token,
    required String taskId,
  }) async {
    final url = '$apiBase/tasks/$taskId';

    print('[API REQUEST] DELETE $url');

    try {
      final response = await _client.delete(
        Uri.parse(url),
        headers: {'accept': '*/*', 'Authorization': 'Bearer $token'},
      );

      print('[API RESPONSE] ${response.statusCode} DELETE $url');
      print('[API RESPONSE BODY] ${response.body}');

      if (response.statusCode != 200 && response.statusCode != 204) {
        throw ApiException(
          'Failed to delete task (status code: ${response.statusCode}).',
        );
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Updates a specific task.
  static Future<Map<String, dynamic>> updateTask({
    required String token,
    required String taskId,
    required bool completed,
    String? title,
  }) async {
    final url = '$apiBase/tasks/$taskId';
    final requestBody = {
      'task': {if (title != null) 'title': title, 'completed': completed},
    };

    print('[API REQUEST] PATCH $url');
    print('[API REQUEST BODY] ${jsonEncode(requestBody)}');

    try {
      final response = await _client.patch(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(requestBody),
      );

      print('[API RESPONSE] ${response.statusCode} PATCH $url');
      print('[API RESPONSE BODY] ${response.body}');

      if (response.statusCode == 204) {
        return {}; // No Content — success, empty body
      }
      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return decoded as Map<String, dynamic>;
      } else {
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to update task.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Creates a new journal entry.
  static Future<Map<String, dynamic>> createJournalEntry({
    required String token,
    required String body,
  }) async {
    const url = '$apiBase/journal_entries';
    final requestBody = {
      'journal_entry': {'body': body},
    };

    print('[API REQUEST] POST $url');
    print('[API REQUEST BODY] ${jsonEncode(requestBody)}');

    try {
      final response = await _client.post(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(requestBody),
      );

      print('[API RESPONSE] ${response.statusCode} POST $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return decoded as Map<String, dynamic>;
      } else {
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to create journal entry.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Updates an existing journal entry.
  static Future<Map<String, dynamic>> updateJournalEntry({
    required String token,
    required String entryId,
    required String body,
  }) async {
    final url = '$apiBase/journal_entries/$entryId';
    final requestBody = {
      'journal_entry': {'body': body},
    };

    print('[API REQUEST] PATCH $url');
    print('[API REQUEST BODY] ${jsonEncode(requestBody)}');

    try {
      final response = await _client.patch(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(requestBody),
      );

      print('[API RESPONSE] ${response.statusCode} PATCH $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 || response.statusCode == 204) {
        return decoded as Map<String, dynamic>;
      } else {
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to update journal entry.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// The three gentle reads everyone sees today. The server chooses them.
  static Future<List<GentleRead>> todaysGentleReads({
    required String token,
  }) async {
    final url = '$apiBase/gentle_reads/today';

    print('[API REQUEST] GET $url');

    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('[API RESPONSE] ${response.statusCode} GET $url');

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is! List) return const [];
        return [
          for (final item in decoded)
            if (item is Map)
              GentleRead.fromJson(Map<String, dynamic>.from(item)),
        ];
      } else {
        final decoded = jsonDecode(response.body);
        final errorMsg =
            decoded is Map
                ? decoded['error'] as String? ?? 'Failed to load gentle reads.'
                : 'Failed to load gentle reads.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Loads one gentle read at random.
  /// Leave [excludeIds] empty when a repeat is allowed. Ids in [excludeIds]
  /// are skipped only when another read is still available.
  static Future<GentleRead?> randomGentleRead({
    required String token,
    List<int> excludeIds = const [],
  }) async {
    final query =
        excludeIds.isEmpty ? '' : '?exclude_ids=${excludeIds.join(',')}';
    final url = '$apiBase/gentle_reads/random$query';

    print('[API REQUEST] GET $url');

    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('[API RESPONSE] ${response.statusCode} GET $url');

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is! Map<String, dynamic>) return null;
        return GentleRead.fromJson(decoded);
      } else if (response.statusCode == 404) {
        return null;
      } else {
        final decoded = jsonDecode(response.body);
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to load gentle read.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Gets a daily page by its date key (YYYY-MM-DD).
  static Future<DailyPageContent?> getDailyPageByDate({
    required String token,
    required String dateKey,
  }) async {
    final url = '$apiBase/daily_pages/$dateKey';

    print('[API REQUEST] GET $url');

    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('[API RESPONSE] ${response.statusCode} GET $url');
      print('[API RESPONSE BODY] ${response.body}');

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        return DailyPageContent.fromJson(decoded);
      } else if (response.statusCode == 404) {
        return null;
      } else {
        final decoded = jsonDecode(response.body);
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to load daily page.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Gets all journal entries.
  static Future<List<dynamic>> getJournalEntries({
    required String token,
  }) async {
    const url = '$apiBase/journal_entries';

    print('[API REQUEST] GET $url');

    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('[API RESPONSE] ${response.statusCode} GET $url');
      print('[API RESPONSE BODY] ${response.body}');

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        return decoded as List<dynamic>;
      } else {
        final decoded = jsonDecode(response.body);
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to get journal entries.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Gets a specific journal entry.
  static Future<Map<String, dynamic>> getJournalEntry({
    required String token,
    required String entryId,
  }) async {
    final url = '$apiBase/journal_entries/$entryId';

    print('[API REQUEST] GET $url');

    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('[API RESPONSE] ${response.statusCode} GET $url');
      print('[API RESPONSE BODY] ${response.body}');

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        return decoded as Map<String, dynamic>;
      } else {
        final decoded = jsonDecode(response.body);
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to get journal entry.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Deletes a specific journal entry.
  static Future<void> deleteJournalEntry({
    required String token,
    required String entryId,
  }) async {
    final url = '$apiBase/journal_entries/$entryId';

    print('[API REQUEST] DELETE $url');

    try {
      final response = await _client.delete(
        Uri.parse(url),
        headers: {'accept': '*/*', 'Authorization': 'Bearer $token'},
      );

      print('[API RESPONSE] ${response.statusCode} DELETE $url');
      print('[API RESPONSE BODY] ${response.body}');

      if (response.statusCode != 200 && response.statusCode != 204) {
        throw ApiException(
          'Failed to delete journal entry (status code: ${response.statusCode}).',
        );
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  // ── Cycle days ──────────────────────────────────────────────────────────────

  /// Fetch ALL cycle days across all months (no filter).
  /// Called once on init; cycle data is never cleared on month navigation.
  static Future<List<Map<String, dynamic>>> fetchAllCycleDays({
    required String token,
  }) async {
    const url = '$apiBase/cycle_days';
    print('[API REQUEST] GET $url');
    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      print('[API RESPONSE] ${response.statusCode} GET $url');
      if (response.statusCode == 200) {
        return (jsonDecode(response.body) as List<dynamic>)
            .cast<Map<String, dynamic>>();
      }
      return [];
    } catch (e) {
      print('[API ERROR] fetchAllCycleDays: $e');
      return [];
    }
  }

  /// Fetch all cycle days for a given month (YYYY-MM).
  static Future<List<Map<String, dynamic>>> fetchMonthCycleDays({
    required String token,
    required String month,
  }) async {
    final url = '$apiBase/cycle_days?month=$month';
    print('[API REQUEST] GET $url');
    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      print('[API RESPONSE] ${response.statusCode} GET $url');
      if (response.statusCode == 200) {
        return (jsonDecode(response.body) as List<dynamic>)
            .cast<Map<String, dynamic>>();
      }
      return [];
    } catch (e) {
      if (e is SessionExpiredException) rethrow;
      print('[API ERROR] fetchMonthCycleDays: $e');
      return [];
    }
  }

  /// Fetches all tasks for a specific month (YYYY-MM).
  static Future<List<Map<String, dynamic>>> fetchMonthTasks({
    required String token,
    required String month,
  }) async {
    final url = '$apiBase/tasks?month=$month';
    print('[API REQUEST] GET $url');
    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      print('[API RESPONSE] ${response.statusCode} GET $url');
      if (response.statusCode == 200) {
        return (jsonDecode(response.body) as List<dynamic>)
            .cast<Map<String, dynamic>>();
      }
      return [];
    } catch (e) {
      if (e is SessionExpiredException) rethrow;
      print('[API ERROR] fetchMonthTasks: $e');
      return [];
    }
  }

  /// Fetches all daily pages for a specific month (YYYY-MM).
  static Future<List<Map<String, dynamic>>> fetchMonthDailyPages({
    required String token,
    required String month,
  }) async {
    final url = '$apiBase/daily_pages?month=$month';
    print('[API REQUEST] GET $url');
    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      print('[API RESPONSE] ${response.statusCode} GET $url');
      if (response.statusCode == 200) {
        return (jsonDecode(response.body) as List<dynamic>)
            .cast<Map<String, dynamic>>();
      }
      return [];
    } catch (e) {
      if (e is SessionExpiredException) rethrow;
      print('[API ERROR] fetchMonthDailyPages: $e');
      return [];
    }
  }

  /// Bulk-create/upsert cycle days — marks 3 consecutive days in one call.
  /// [dateKeys] = list of YYYY-MM-DD strings.
  static Future<List<Map<String, dynamic>>> bulkCreateCycleDays({
    required String token,
    required List<String> dateKeys,
  }) async {
    const url = '$apiBase/cycle_days/bulk_create';
    print('[API REQUEST] POST $url');
    try {
      final response = await _client.post(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'date_keys': dateKeys}),
      );
      print('[API RESPONSE] ${response.statusCode} POST $url');
      if (response.statusCode == 201) {
        return (jsonDecode(response.body) as List<dynamic>)
            .cast<Map<String, dynamic>>();
      }
      return [];
    } catch (e) {
      if (e is SessionExpiredException) rethrow;
      print('[API ERROR] bulkCreateCycleDays: $e');
      return [];
    }
  }

  /// Delete a single cycle day by its API ID.
  static Future<void> deleteCycleDay({
    required String token,
    required String cycleDayId,
  }) async {
    final url = '$apiBase/cycle_days/$cycleDayId';
    print('[API REQUEST] DELETE $url');
    try {
      final response = await _client.delete(
        Uri.parse(url),
        headers: {'accept': '*/*', 'Authorization': 'Bearer $token'},
      );
      print('[API RESPONSE] ${response.statusCode} DELETE $url');
    } catch (e) {
      if (e is SessionExpiredException) rethrow;
      print('[API ERROR] deleteCycleDay: $e');
    }
  }

  /// Gets all shopping items.
  static Future<List<dynamic>> getShoppingItems({required String token}) async {
    const url = '$apiBase/shopping_items';

    print('[API REQUEST] GET $url');

    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('[API RESPONSE] ${response.statusCode} GET $url');
      print('[API RESPONSE BODY] ${response.body}');

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        return decoded as List<dynamic>;
      } else {
        final decoded = jsonDecode(response.body);
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to get shopping items.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  // ── Categories ───────────────────────────────────────────────────────────────

  /// Fetches shopping or task categories. The two lists are separate.
  static Future<List<Map<String, dynamic>>> getShoppingCategories({
    required String token,
    String kind = 'shopping',
  }) async {
    final url = '$apiBase/categories?kind=${Uri.encodeQueryComponent(kind)}';
    print('[API REQUEST] GET $url');
    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );
      print('[API RESPONSE] ${response.statusCode} GET $url');
      print('[API RESPONSE BODY categories] ${response.body}');
      if (response.statusCode == 200) {
        return (jsonDecode(response.body) as List<dynamic>)
            .cast<Map<String, dynamic>>();
      }
      return [];
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      return [];
    } catch (e) {
      print('[API ERROR] getShoppingCategories: $e');
      return [];
    }
  }

  /// Creates a user-owned shopping category.
  static Future<Map<String, dynamic>?> createShoppingCategory({
    required String token,
    required String name,
    String? icon,
    String kind = 'shopping',
  }) async {
    const url = '$apiBase/categories';
    final requestBody = {
      'category': {
        'name': name,
        'kind': kind,
        if (icon != null) 'icon': icon,
      },
    };
    print('[API REQUEST] POST $url');
    print('[API REQUEST BODY] ${jsonEncode(requestBody)}');
    try {
      final response = await _client.post(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(requestBody),
      );
      print('[API RESPONSE] ${response.statusCode} POST $url');
      print('[API RESPONSE BODY createShoppingCategory] ${response.body}');
      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return decoded as Map<String, dynamic>;
      }
      final errorMsg =
          decoded['errors'] != null
              ? (decoded['errors'] as List).join(', ')
              : decoded['error'] as String? ?? 'Failed to create category.';
      throw ApiException(errorMsg);
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] createShoppingCategory: $e');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Deletes a user-owned shopping category.
  static Future<void> deleteShoppingCategory({
    required String token,
    required int categoryId,
  }) async {
    final url = '$apiBase/categories/$categoryId';
    print('[API REQUEST] DELETE $url');
    try {
      final response = await _client.delete(
        Uri.parse(url),
        headers: {'accept': '*/*', 'Authorization': 'Bearer $token'},
      );
      print('[API RESPONSE] ${response.statusCode} DELETE $url');
      if (response.statusCode != 200 && response.statusCode != 204) {
        throw ApiException(
          'Failed to delete category (status: ${response.statusCode}).',
        );
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] deleteShoppingCategory: $e');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Creates a new shopping item.
  static Future<Map<String, dynamic>> createShoppingItem({
    required String token,
    required String name,
    required bool checked,
    int? categoryId,
  }) async {
    const url = '$apiBase/shopping_items';
    final requestBody = {
      'shopping_item': {
        'name': name,
        'checked': checked,
        if (categoryId != null) 'category_id': categoryId,
      },
    };

    print('[API REQUEST] POST $url');
    print('[API REQUEST BODY] ${jsonEncode(requestBody)}');

    try {
      final response = await _client.post(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(requestBody),
      );

      print('[API RESPONSE] ${response.statusCode} POST $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return decoded as Map<String, dynamic>;
      } else {
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to create shopping item.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Updates an existing shopping item.
  static Future<Map<String, dynamic>> updateShoppingItem({
    required String token,
    required String itemId,
    String? name,
    required bool checked,
    int? categoryId,
  }) async {
    final url = '$apiBase/shopping_items/$itemId';
    final requestBody = {
      'shopping_item': {
        if (name != null) 'name': name,
        'checked': checked,
        if (categoryId != null) 'category_id': categoryId,
      },
    };

    print('[API REQUEST] PATCH $url');
    print('[API REQUEST BODY] ${jsonEncode(requestBody)}');

    try {
      final response = await _client.patch(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(requestBody),
      );

      print('[API RESPONSE] ${response.statusCode} PATCH $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 || response.statusCode == 204) {
        return decoded as Map<String, dynamic>;
      } else {
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to update shopping item.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Deletes a specific shopping item.
  static Future<void> deleteShoppingItem({
    required String token,
    required String itemId,
  }) async {
    final url = '$apiBase/shopping_items/$itemId';

    print('[API REQUEST] DELETE $url');

    try {
      final response = await _client.delete(
        Uri.parse(url),
        headers: {'accept': '*/*', 'Authorization': 'Bearer $token'},
      );

      print('[API RESPONSE] ${response.statusCode} DELETE $url');
      print('[API RESPONSE BODY] ${response.body}');

      if (response.statusCode != 200 && response.statusCode != 204) {
        throw ApiException(
          'Failed to delete shopping item (status code: ${response.statusCode}).',
        );
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Gets all circle posts.
  static Future<List<dynamic>> getCirclePosts({required String token}) async {
    const url = '$apiBase/circle_posts';

    print('[API REQUEST] GET $url');

    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('[API RESPONSE] ${response.statusCode} GET $url');
      print('[API RESPONSE BODY] ${response.body}');

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is List) {
          return decoded;
        } else if (decoded is Map<String, dynamic> &&
            decoded['posts'] is List) {
          return decoded['posts'] as List<dynamic>;
        }
        return [];
      } else {
        final decoded = jsonDecode(response.body);
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to get circle posts.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Gets all circle post moods from /api/v1/circle_posts/moods.
  static Future<List<CircleMood>> getCircleMoods({
    required String token,
  }) async {
    const url = '$apiBase/circle_posts/moods';

    print('[API REQUEST] GET $url');

    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('[API RESPONSE] ${response.statusCode} GET $url');
      print('[API RESPONSE BODY] ${response.body}');

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is List) {
          return decoded
              .whereType<Map<String, dynamic>>()
              .map(CircleMood.fromJson)
              .toList();
        }
      } else {
        final decoded = jsonDecode(response.body);
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to get circle moods.';
        throw ApiException(errorMsg);
      }
      return [];
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Creates a new circle post.
  static Future<Map<String, dynamic>> createCirclePost({
    required String token,
    required String body,
    bool? isAnon,
    bool anonymous = false,
    String? topicTag,
  }) async {
    const url = '$apiBase/circle_posts';
    final isAnonymous = isAnon ?? anonymous;
    final requestBody = {
      'circle_post': {
        'body': body,
        'anonymous': isAnonymous,
        if (topicTag != null && topicTag.trim().isNotEmpty)
          'topic_tag': topicTag.trim(),
      },
    };

    print('[API REQUEST] POST $url');
    print('[API REQUEST BODY] ${jsonEncode(requestBody)}');

    try {
      final response = await _client.post(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(requestBody),
      );

      print('[API RESPONSE] ${response.statusCode} POST $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return decoded as Map<String, dynamic>;
      } else {
        String errorMsg = 'Failed to create circle post.';
        if (decoded is Map) {
          if (decoded['error'] != null) {
            errorMsg = decoded['error'].toString();
          } else if (decoded['errors'] != null) {
            if (decoded['errors'] is List) {
              errorMsg = (decoded['errors'] as List).join(', ');
            } else {
              errorMsg = decoded['errors'].toString();
            }
          }
        }
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Responds to a circle post (with a mood or text reply).
  /// Endpoint: POST /api/v1/circle_posts/:postId/respond
  static Future<Map<String, dynamic>> respondToCirclePost({
    required String token,
    required String postId,
    String? moodKey,
    String? body,
    bool anonymous = true,
  }) async {
    final url = '$apiBase/circle_posts/$postId/respond';
    final Map<String, dynamic> requestBody = {'anonymous': anonymous};
    if (moodKey != null && moodKey.isNotEmpty) {
      requestBody['mood_key'] = moodKey;
    }
    if (body != null && body.isNotEmpty) {
      requestBody['body'] = body;
    }

    print('[API REQUEST] POST $url');
    print('[API REQUEST BODY] ${jsonEncode(requestBody)}');

    try {
      final response = await _client.post(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(requestBody),
      );

      print('[API RESPONSE] ${response.statusCode} POST $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return decoded as Map<String, dynamic>;
      }
      var errorMsg = 'Failed to send response.';
      String? code;
      if (decoded is Map) {
        if (decoded['error'] != null) {
          errorMsg = decoded['error'].toString();
        } else if (decoded['errors'] is List) {
          errorMsg = (decoded['errors'] as List).join(', ');
        } else if (decoded['errors'] != null) {
          errorMsg = decoded['errors'].toString();
        }
        code = decoded['code']?.toString();
      }
      throw ApiException(errorMsg, code: code);
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Deletes one of the current user's circle posts.
  static Future<void> deleteCirclePost({
    required String token,
    required String postId,
  }) async {
    final url = '$apiBase/circle_posts/$postId';

    print('[API REQUEST] DELETE $url');

    try {
      final response = await _client.delete(
        Uri.parse(url),
        headers: {'accept': '*/*', 'Authorization': 'Bearer $token'},
      );

      print('[API RESPONSE] ${response.statusCode} DELETE $url');

      if (response.statusCode != 200 && response.statusCode != 204) {
        throw ApiException('Failed to delete post.');
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Deletes one of the current user's written comments.
  static Future<void> deleteCircleComment({
    required String token,
    required String postId,
    required int commentId,
  }) async {
    final url = '$apiBase/circle_posts/$postId/comments/$commentId';

    print('[API REQUEST] DELETE $url');

    try {
      final response = await _client.delete(
        Uri.parse(url),
        headers: {'accept': '*/*', 'Authorization': 'Bearer $token'},
      );

      print('[API RESPONSE] ${response.statusCode} DELETE $url');

      if (response.statusCode != 200 && response.statusCode != 204) {
        throw ApiException('Failed to delete comment.');
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Gets the user's profile.
  static Future<Map<String, dynamic>> getProfile({
    required String token,
  }) async {
    const url = '$apiBase/profile';

    print('[API REQUEST] GET $url');

    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('[API RESPONSE] ${response.statusCode} GET $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return decoded as Map<String, dynamic>;
      } else {
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to get profile.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Updates the user's profile.
  static Future<Map<String, dynamic>> updateProfile({
    required String token,
    required Map<String, dynamic> profileParams,
  }) async {
    const url = '$apiBase/profile';
    final requestBody = {'profile': profileParams};

    print('[API REQUEST] PATCH $url');
    print('[API REQUEST BODY] ${jsonEncode(requestBody)}');

    try {
      final response = await _client.patch(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(requestBody),
      );

      print('[API RESPONSE] ${response.statusCode} PATCH $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 || response.statusCode == 204) {
        return decoded as Map<String, dynamic>;
      } else {
        String errorMsg = 'Failed to update profile.';
        if (decoded is Map) {
          if (decoded['error'] != null) {
            errorMsg = decoded['error'].toString();
          } else if (decoded['errors'] != null) {
            if (decoded['errors'] is List) {
              errorMsg = (decoded['errors'] as List).join(', ');
            } else {
              errorMsg = decoded['errors'].toString();
            }
          }
        }
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Uploads a profile picture to the server.
  /// Returns the URL string stored on the server.
  static Future<String> uploadProfilePicture({
    required String token,
    required String imagePath,
  }) async {
    const url = '$apiBase/uploads/profile_picture';
    print('[API REQUEST] POST $url');
    try {
      final request = http.MultipartRequest('POST', Uri.parse(url));
      request.headers['Authorization'] = 'Bearer $token';
      request.headers['accept'] = 'application/json';
      request.files.add(
        await http.MultipartFile.fromPath(
          'image',
          imagePath,
          contentType: _imageMediaType(imagePath),
        ),
      );

      final streamed = await _client.send(request);
      final response = await http.Response.fromStream(streamed);

      print('[API RESPONSE] ${response.statusCode} POST $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return decoded['url'] as String;
      } else {
        throw ApiException(decoded['error'] as String? ?? 'Upload failed.');
      }
    } on http.ClientException catch (e) {
      throw ApiException('Network error: ${e.message}');
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Gets all memories.
  static Future<List<dynamic>> getMemories({required String token}) async {
    const url = '$apiBase/memories';

    print('[API REQUEST] GET $url');

    try {
      final response = await _client.get(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
      );

      print('[API RESPONSE] ${response.statusCode} GET $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return decoded as List<dynamic>;
      } else {
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to get memories.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Creates a new memory.
  /// Creates a new memory. Sends multipart when [imagePath] is provided.
  static Future<Map<String, dynamic>> createMemory({
    required String token,
    required String title,
    String? description,
    String? imagePath,
  }) async {
    const url = '$apiBase/memories';

    print('[API REQUEST] POST $url');

    try {
      final request = http.MultipartRequest('POST', Uri.parse(url));
      request.headers['Authorization'] = 'Bearer $token';
      request.headers['accept'] = 'application/json';
      request.fields['title'] = title;
      if (description != null) request.fields['description'] = description;
      if (imagePath != null) {
        request.files.add(
          await http.MultipartFile.fromPath(
            'image',
            imagePath,
            contentType: _imageMediaType(imagePath),
          ),
        );
      }

      final streamed = await _client.send(request);
      final response = await http.Response.fromStream(streamed);

      print('[API RESPONSE] ${response.statusCode} POST $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return decoded as Map<String, dynamic>;
      } else {
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to create memory.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Updates a specific memory. Sends multipart when [imagePath] is provided.
  static Future<Map<String, dynamic>> updateMemory({
    required String token,
    required String memoryId,
    String? title,
    String? description,
    String? imagePath,
  }) async {
    final url = '$apiBase/memories/$memoryId';

    print('[API REQUEST] PATCH $url');

    try {
      // PATCH doesn't support multipart in some servers; use POST with _method override
      final request = http.MultipartRequest('POST', Uri.parse(url));
      request.headers['Authorization'] = 'Bearer $token';
      request.headers['accept'] = 'application/json';
      request.fields['_method'] = 'PATCH';
      if (title != null) request.fields['title'] = title;
      if (description != null) request.fields['description'] = description;
      if (imagePath != null) {
        request.files.add(
          await http.MultipartFile.fromPath(
            'image',
            imagePath,
            contentType: _imageMediaType(imagePath),
          ),
        );
      }

      final streamed = await _client.send(request);
      final response = await http.Response.fromStream(streamed);

      print('[API RESPONSE] ${response.statusCode} PATCH $url');
      print('[API RESPONSE BODY] ${response.body}');

      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200 || response.statusCode == 204) {
        return decoded as Map<String, dynamic>;
      } else {
        final errorMsg =
            decoded['error'] as String? ?? 'Failed to update memory.';
        throw ApiException(errorMsg);
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Deletes a specific memory.
  static Future<void> deleteMemory({
    required String token,
    required String memoryId,
  }) async {
    final url = '$apiBase/memories/$memoryId';

    print('[API REQUEST] DELETE $url');

    try {
      final response = await _client.delete(
        Uri.parse(url),
        headers: {'accept': '*/*', 'Authorization': 'Bearer $token'},
      );

      print('[API RESPONSE] ${response.statusCode} DELETE $url');
      print('[API RESPONSE BODY] ${response.body}');

      if (response.statusCode != 200 && response.statusCode != 204) {
        throw ApiException(
          'Failed to delete memory (status code: ${response.statusCode}).',
        );
      }
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Saves user answers for a daily page (upserts by date_key).
  static Future<Map<String, dynamic>?> saveDailyPageAnswers({
    required String token,
    required String dateKey,
    String? reflectionAnswer,
    String? reflectionFollowupAnswer,
    String? nightReflectionAnswer,
  }) async {
    const url = '$apiBase/daily_pages';
    final body = {
      'daily_page': {
        'date_key': dateKey,
        if (reflectionAnswer != null) 'reflection_answer': reflectionAnswer,
        if (reflectionFollowupAnswer != null)
          'reflection_followup_answer': reflectionFollowupAnswer,
        if (nightReflectionAnswer != null)
          'night_reflection_answer': nightReflectionAnswer,
      },
    };
    print('[API REQUEST] POST $url');
    try {
      final response = await _client.post(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      );
      print('[API RESPONSE] ${response.statusCode} POST $url');
      if (response.statusCode == 200 || response.statusCode == 201) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      print('[API ERROR] saveDailyPageAnswers: ${response.body}');
      return null;
    } catch (e) {
      print('[API ERROR] saveDailyPageAnswers: $e');
      return null;
    }
  }

  /// Updates a shopping category name/icon/position.
  static Future<Map<String, dynamic>> updateShoppingCategory({
    required String token,
    required int categoryId,
    String? name,
    String? icon,
    int? position,
  }) async {
    final url = '$apiBase/categories/$categoryId';
    final body = {
      'category': {
        if (name != null) 'name': name,
        if (icon != null) 'icon': icon,
        if (position != null) 'position': position,
      },
    };
    print('[API REQUEST] PATCH $url');
    try {
      final response = await _client.patch(
        Uri.parse(url),
        headers: {
          'accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode(body),
      );
      print('[API RESPONSE] ${response.statusCode} PATCH $url');
      final decoded = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return decoded as Map<String, dynamic>;
      }
      throw ApiException(
        decoded['error'] as String? ?? 'Failed to update category.',
      );
    } on http.ClientException catch (e) {
      throw ApiException('Network error: ${e.message}');
    } catch (e) {
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  // ---------------------------------------------------------------------------
  // Circle safety: report, block, community guidelines
  // ---------------------------------------------------------------------------

  static Future<Map<String, dynamic>> _safetyRequest(
    String method,
    String path,
    String token, {
    Map<String, dynamic>? body,
  }) async {
    final url = '$apiBase$path';
    print('[API REQUEST] $method $url');
    final headers = {
      'accept': 'application/json',
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
    try {
      final uri = Uri.parse(url);
      final http.Response response;
      switch (method) {
        case 'GET':
          response = await _client.get(uri, headers: headers);
        case 'DELETE':
          response = await _client.delete(uri, headers: headers);
        default:
          response = await _client.post(
            uri,
            headers: headers,
            body: jsonEncode(body ?? <String, dynamic>{}),
          );
      }
      print('[API RESPONSE] ${response.statusCode} $method $url');

      final raw = response.body.trim();
      final decoded = raw.isEmpty ? <String, dynamic>{} : jsonDecode(raw);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
      }
      var message = 'Something went wrong. Please try again.';
      String? code;
      if (decoded is Map) {
        if (decoded['error'] != null) {
          message = decoded['error'].toString();
        } else if (decoded['errors'] is List) {
          message = (decoded['errors'] as List).join(', ');
        }
        code = decoded['code']?.toString();
      }
      throw ApiException(message, code: code);
    } on http.ClientException catch (e) {
      print('[API ERROR] ClientException: ${e.message}');
      throw ApiException(
        'Network error: Please check your internet connection.',
      );
    } catch (e) {
      print('[API ERROR] Exception: ${e.toString()}');
      if (e is ApiException) rethrow;
      throw ApiException('An unexpected error occurred: ${e.toString()}');
    }
  }

  /// Reports a Circle post, or one of its comments when [commentId] is set.
  /// Endpoint: POST /api/v1/circle_posts/:id[/comments/:commentId]/report
  static Future<void> reportCircleContent({
    required String token,
    required String postId,
    int? commentId,
    required String reason,
    String? details,
  }) async {
    final path = commentId == null
        ? '/circle_posts/$postId/report'
        : '/circle_posts/$postId/comments/$commentId/report';
    await _safetyRequest(
      'POST',
      path,
      token,
      body: {
        'reason': reason,
        if (details != null && details.trim().isNotEmpty)
          'details': details.trim(),
      },
    );
  }

  /// Blocks the author of a post, or of one of its comments.
  /// Endpoint: POST /api/v1/circle_posts/:id[/comments/:commentId]/block
  static Future<void> blockCircleAuthor({
    required String token,
    required String postId,
    int? commentId,
  }) async {
    final path = commentId == null
        ? '/circle_posts/$postId/block'
        : '/circle_posts/$postId/comments/$commentId/block';
    await _safetyRequest('POST', path, token);
  }

  /// The members this user has blocked. Labels never reveal anonymous authors.
  /// Endpoint: GET /api/v1/blocks
  static Future<List<Map<String, dynamic>>> getBlockedMembers({
    required String token,
  }) async {
    final result = await _safetyRequest('GET', '/blocks', token);
    final blocks = result['blocks'];
    if (blocks is! List) return [];
    return blocks
        .whereType<Map>()
        .map((b) => Map<String, dynamic>.from(b))
        .toList();
  }

  /// Endpoint: DELETE /api/v1/blocks/:id
  static Future<void> unblockMember({
    required String token,
    required int blockId,
  }) async {
    await _safetyRequest('DELETE', '/blocks/$blockId', token);
  }

  /// Whether this member has accepted the Community Guidelines.
  /// Endpoint: GET /api/v1/terms
  static Future<bool> getTermsAccepted({required String token}) async {
    final result = await _safetyRequest('GET', '/terms', token);
    return result['accepted'] == true;
  }

  /// Endpoint: POST /api/v1/terms/accept
  static Future<void> acceptTerms({required String token}) async {
    await _safetyRequest('POST', '/terms/accept', token);
  }
}
