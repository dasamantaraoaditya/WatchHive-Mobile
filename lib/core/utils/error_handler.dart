import 'dart:io';
import 'package:dio/dio.dart';

class AppErrorHandler {
  /// Converts any error object or exception into a clean, concise,
  /// human-readable message suitable for display in UI toasts and error screens.
  static String toUserFriendlyMessage(
    dynamic error, {
    String? defaultMessage,
    String? action,
  }) {
    if (error == null) {
      return defaultMessage ?? 'An unexpected issue occurred. Please try again.';
    }

    // 1. Handle DioException specifically
    if (error is DioException) {
      return _handleDioException(error, action: action, defaultMessage: defaultMessage);
    }

    // 2. Handle SocketException (network failure)
    if (error is SocketException) {
      return _formatWithAction(
        'Unable to connect to WatchersHive. Please check your internet connection and try again.',
        action: action,
      );
    }

    // 3. Handle FormatException
    if (error is FormatException) {
      return _formatWithAction(
        'Received an unexpected response from the server. Please try again.',
        action: action,
      );
    }

    // 4. Handle String or general Exception
    final rawString = error.toString().trim();
    return sanitize(rawString, action: action, defaultMessage: defaultMessage);
  }

  static String _handleDioException(
    DioException dioError, {
    String? action,
    String? defaultMessage,
  }) {
    switch (dioError.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return _formatWithAction(
          'Connection timed out. Please check your network and try again.',
          action: action,
        );

      case DioExceptionType.connectionError:
        return _formatWithAction(
          'Unable to reach WatchersHive servers. Please check your internet connection.',
          action: action,
        );

      case DioExceptionType.cancel:
        return 'Request was cancelled.';

      case DioExceptionType.badCertificate:
        return 'Security certificate verification failed.';

      case DioExceptionType.badResponse:
        final response = dioError.response;
        final statusCode = response?.statusCode;
        final path = dioError.requestOptions.path.toLowerCase();

        // Try extracting backend error message first
        final backendMessage = _extractBackendMessage(response?.data);
        if (backendMessage != null && backendMessage.isNotEmpty) {
          return backendMessage;
        }

        // If it's a 404, provide contextual, graceful message
        if (statusCode == 404) {
          if (path.contains('/entries') || path.contains('/entry')) {
            return _formatWithAction(
              'This post is no longer available or has been deleted.',
              action: action,
            );
          } else if (path.contains('/users') || path.contains('/user')) {
            return _formatWithAction(
              'This user profile could not be found.',
              action: action,
            );
          } else if (path.contains('/tmdb') || path.contains('/movie') || path.contains('/tv')) {
            return _formatWithAction(
              'Movie or show details could not be found.',
              action: action,
            );
          } else if (path.contains('/comments')) {
            return _formatWithAction(
              'This comment is no longer available.',
              action: action,
            );
          }
          return _formatWithAction(
            'The requested item is no longer available or could not be found.',
            action: action,
          );
        }

        if (statusCode != null) {
          if (statusCode == 400) {
            return _formatWithAction('Invalid request details. Please check and try again.', action: action);
          } else if (statusCode == 401) {
            return 'Your session has expired. Please log in again to continue.';
          } else if (statusCode == 403) {
            return 'This content is private or you do not have permission to view it.';
          } else if (statusCode == 409) {
            return _formatWithAction('This item is already added or in conflict.', action: action);
          } else if (statusCode == 413) {
            return 'The uploaded image or file is too large. Please choose a smaller one.';
          } else if (statusCode == 422) {
            return 'The submitted data was incomplete or invalid.';
          } else if (statusCode == 423) {
            return 'Account temporarily locked due to consecutive failed login attempts. Please try again in 15 minutes or reset your password.';
          } else if (statusCode == 429) {
            return 'Too many requests. Please slow down and try again in a few seconds.';
          } else if (statusCode >= 500) {
            return 'Our hive is temporarily unavailable due to high traffic. Please try again shortly.';
          }
        }
        break;

      case DioExceptionType.unknown:
      default:
        final underlying = dioError.error;
        if (underlying is SocketException) {
          return _formatWithAction(
            'Unable to connect to the server. Please check your internet connection.',
            action: action,
          );
        }
        break;
    }

    return defaultMessage ?? 'Something went wrong. Please try again.';
  }

  /// Extracts readable error text from common backend response structures:
  /// e.g. {"message": "Invalid password"}, {"error": "..."}, or {"errors": ["..."]}
  static String? _extractBackendMessage(dynamic data) {
    if (data == null) return null;

    if (data is Map<String, dynamic>) {
      // 1. Check detailed validation errors first (e.g., from express-validator details array)
      if (data['details'] is List && (data['details'] as List).isNotEmpty) {
        final first = (data['details'] as List).first;
        if (first is Map && first['message'] is String && (first['message'] as String).trim().isNotEmpty) {
          return _cleanMessage(first['message'] as String);
        } else if (first is String && first.trim().isNotEmpty) {
          return _cleanMessage(first);
        }
      }

      // 2. Check message field
      if (data['message'] is String && (data['message'] as String).trim().isNotEmpty) {
        final msg = data['message'] as String;
        if (!msg.toLowerCase().contains('validation failed')) {
          return _cleanMessage(msg);
        }
      }

      // 3. Check error field
      if (data['error'] is String && (data['error'] as String).trim().isNotEmpty) {
        final err = data['error'] as String;
        if (!err.toLowerCase().contains('validation failed')) {
          return _cleanMessage(err);
        }
      }

      if (data['detail'] is String && (data['detail'] as String).trim().isNotEmpty) {
        final detail = data['detail'] as String;
        if (!detail.toLowerCase().contains('validation failed')) {
          return _cleanMessage(detail);
        }
      }

      if (data['errors'] is List && (data['errors'] as List).isNotEmpty) {
        final first = (data['errors'] as List).first;
        if (first is String && first.trim().isNotEmpty) return _cleanMessage(first);
        if (first is Map) {
          final msg = first['message'] ?? first['msg'];
          if (msg is String && msg.trim().isNotEmpty) return _cleanMessage(msg);
        }
      }

      // If backend explicitly sent "validation failed" with no other readable details
      final rawError = (data['error'] ?? data['message'])?.toString().toLowerCase() ?? '';
      if (rawError.contains('validation failed')) {
        return 'Please verify the details you entered and try again.';
      }
    } else if (data is String && data.trim().isNotEmpty) {
      if (!data.startsWith('<') && !data.contains('<!DOCTYPE')) {
        if (data.toLowerCase().contains('validation failed')) {
          return 'Please verify the details you entered and try again.';
        }
        return _cleanMessage(data);
      }
    }

    return null;
  }

  /// Sanitizes any raw exception string, stripping exception names,
  /// stack traces, and internal technical jargon.
  static String sanitize(
    String raw, {
    String? action,
    String? defaultMessage,
  }) {
    if (raw.isEmpty) {
      return defaultMessage ?? 'An unexpected issue occurred. Please try again.';
    }

    // Strip common exception prefixes anywhere at the start
    var cleaned = raw
        .replaceAll(RegExp(r'^Exception:\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'^DioException\s*\[.*?\]:\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'^SocketException:\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'^FormatException:\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'^PlatformException\([^)]*\),\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'^StateError\([^)]*\):\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'^TypeError:\s*', caseSensitive: false), '')
        .trim();

    // Check for network / timeout / raw Dio boilerplate early so HTTP dump strings never leak
    final lower = cleaned.toLowerCase();
    if (lower.contains('dioexception') ||
        lower.contains('requestoptions.validatestatus') ||
        lower.contains('in order to resolve this exception') ||
        lower.contains('developer.mozilla.org/en-us/docs/web/http/status')) {
      final embeddedJson = RegExp(r'"(?:message|error|detail)"\s*:\s*"([^"]+)"').firstMatch(cleaned);
      if (embeddedJson != null && embeddedJson.group(1) != null) {
        return _formatWithAction(_cleanMessage(embeddedJson.group(1)!), action: action);
      }

      final actionPrefixMatch = RegExp(r'^([^:\n\[]{3,60}):\s*DioException', caseSensitive: false).firstMatch(cleaned);
      final effectiveAction = action ?? actionPrefixMatch?.group(1)?.trim();

      if (lower.contains('timeout') || lower.contains('timed out')) {
        return _formatWithAction(
          'Connection timed out. Please check your network and try again.',
          action: effectiveAction,
        );
      }
      if (lower.contains('connection error') ||
          lower.contains('connectionerror') ||
          lower.contains('connection refused') ||
          lower.contains('failed host lookup') ||
          lower.contains('network')) {
        return _formatWithAction(
          'Unable to reach WatchersHive servers. Please check your internet connection.',
          action: effectiveAction,
        );
      }
      if (lower.contains('bad certificate') || lower.contains('badcertificate')) {
        return _formatWithAction(
          'Security certificate verification failed.',
          action: effectiveAction,
        );
      }

      final codeMatch = RegExp(r'status code of (\d{3})').firstMatch(lower);
      final statusCode = codeMatch != null ? int.tryParse(codeMatch.group(1)!) : null;
      if (statusCode != null) {
        if (statusCode == 400) {
          return _formatWithAction('Invalid request details. Please check and try again.', action: effectiveAction);
        } else if (statusCode == 401) {
          return 'Your session has expired. Please log in again to continue.';
        } else if (statusCode == 403) {
          return 'This content is private or you do not have permission to view it.';
        } else if (statusCode == 404) {
          return _formatWithAction('This item is no longer available or could not be found.', action: effectiveAction);
        } else if (statusCode == 408) {
          return _formatWithAction('The request timed out. Please try again.', action: effectiveAction);
        } else if (statusCode == 409) {
          return _formatWithAction('This item is already added or in conflict.', action: effectiveAction);
        } else if (statusCode == 413) {
          return 'The uploaded image or file is too large. Please choose a smaller one.';
        } else if (statusCode == 422) {
          return 'The submitted data was incomplete or invalid.';
        } else if (statusCode == 423) {
          return 'Account temporarily locked due to consecutive failed login attempts. Please try again in 15 minutes or reset your password.';
        } else if (statusCode == 429) {
          return 'Too many requests. Please slow down and try again in a few seconds.';
        } else if (statusCode >= 500) {
          return 'Our hive is temporarily unavailable due to high traffic. Please try again shortly.';
        }
      }

      return _formatWithAction(
        defaultMessage ?? 'Something went wrong. Please try again.',
        action: effectiveAction,
      );
    }
    if (lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('connection refused') ||
        lower.contains('network is unreachable') ||
        lower.contains('connection error') ||
        lower.contains('connection reset') ||
        lower.contains('broken pipe') ||
        lower.contains('clientexception with socketexception')) {
      return _formatWithAction(
        'Unable to reach server. Please check your connection and try again.',
        action: action,
      );
    }

    if (lower.contains('timeout') || lower.contains('timed out')) {
      return _formatWithAction(
        'The request timed out. Please check your connection and try again.',
        action: action,
      );
    }

    if (lower.contains('session expired') || lower.contains('401') || lower.contains('unauthorized')) {
      return 'Session expired. Please log in again.';
    }

    if (lower.contains('403') || lower.contains('forbidden')) {
      return 'You do not have permission for this action.';
    }

    // Mask 404 / not found
    if (lower.contains('404') || lower.contains('not found') || lower.contains('not_found') || lower.contains('cannot find')) {
      if (lower.contains('post') || lower.contains('entry')) {
        return _formatWithAction('This post is no longer available or has been deleted.', action: action);
      }
      if (lower.contains('user') || lower.contains('profile')) {
        return _formatWithAction('This user profile could not be found.', action: action);
      }
      return _formatWithAction('This item is no longer available or could not be found.', action: action);
    }

    if (lower.contains('500') ||
        lower.contains('502') ||
        lower.contains('503') ||
        lower.contains('internal server error') ||
        lower.contains('bad gateway') ||
        lower.contains('server error')) {
      return 'Our hive is experiencing high traffic. Please try again shortly.';
    }

    if (lower.contains('null check operator used on a null value') ||
        lower.contains('rangeerror') ||
        lower.contains('nosuchmethod') ||
        lower.contains('unhandled') ||
        lower.contains('stack trace') ||
        lower.contains('closure') ||
        lower.contains('typeerror') ||
        lower.contains('is not a subtype of type') ||
        lower.contains('in type cast') ||
        lower.contains("of 'index'") ||
        lower.contains('formatexception') ||
        lower.contains('databaseexception') ||
        lower.contains('sqlite')) {
      return _formatWithAction(
        defaultMessage ?? 'Something went wrong. Please try again.',
        action: action,
      );
    }

    // Try to extract embedded JSON message if present
    if (cleaned.contains('{"message":') || cleaned.contains('{"error":')) {
      final match = RegExp(r'"(?:message|error)"\s*:\s*"([^"]+)"').firstMatch(cleaned);
      if (match != null && match.group(1) != null) {
        return _cleanMessage(match.group(1)!);
      }
    }

    // If cleaned string has an action prefix like "Failed to add: something"
    if (cleaned.contains(': ')) {
      final parts = cleaned.split(': ');
      if (parts.length > 1) {
        final lastPart = parts.last.trim();
        final lastLower = lastPart.toLowerCase();
        // If the last part is a clean human message without technical jargon, use it
        if (!lastLower.contains('[') &&
            !lastLower.contains('exception') &&
            !lastLower.contains('error') &&
            !lastLower.contains('dio') &&
            !lastLower.contains('http') &&
            !lastLower.contains('requestoptions') &&
            !lastLower.contains('validatestatus') &&
            lastPart.length < 80) {
          cleaned = lastPart;
        } else {
          // If the last part is technical, return the action prefix with a friendly message
          final actionPrefix = parts.first.trim();
          return '$actionPrefix. Please try again.';
        }
      }
    }

    // If the message still looks like a raw technical error or code
    final finalLower = cleaned.toLowerCase();
    if (finalLower.contains('exception') ||
        finalLower.contains('dio') ||
        finalLower.contains('http') ||
        finalLower.contains('socket') ||
        finalLower.contains('error: ') ||
        finalLower.contains('failed host') ||
        finalLower.contains('requestoptions') ||
        finalLower.contains('validatestatus') ||
        cleaned.startsWith('{') ||
        finalLower.contains('xmlhttprequest') ||
        finalLower.contains('dart:') ||
        finalLower.contains('.dart')) {
      return defaultMessage ?? 'An unexpected issue occurred. Please try again.';
    }

    // Cap length to avoid wall of text
    if (cleaned.length > 100) {
      cleaned = '${cleaned.substring(0, 97)}...';
    }

    return _cleanMessage(cleaned);
  }

  static String _cleanMessage(String msg) {
    var text = msg.trim();
    if (text.isEmpty) return 'Operation failed. Please try again.';
    // Ensure capitalization
    if (text.isNotEmpty) {
      text = text[0].toUpperCase() + text.substring(1);
    }
    // Ensure terminal punctuation if it reads like a full sentence
    if (!text.endsWith('.') && !text.endsWith('!') && !text.endsWith('?')) {
      text = '$text.';
    }
    return text;
  }

  static String _formatWithAction(String message, {String? action}) {
    if (action != null && action.trim().isNotEmpty) {
      final cleanAction = action.trim();
      return '$cleanAction: $message';
    }
    return message;
  }
}
