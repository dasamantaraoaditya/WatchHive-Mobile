import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Native helper for interacting with Instagram Stories on iOS via UIPasteboard
/// and custom URL scheme (instagram-stories://share).
class InstagramShareHelper {
  static const MethodChannel _channel = MethodChannel('com.watchhive/instagram_share');

  /// Checks if Instagram is installed and can accept Instagram Stories on iOS.
  static Future<bool> isInstagramInstalled() async {
    if (!Platform.isIOS) return false;
    try {
      final bool? isInstalled = await _channel.invokeMethod<bool>('isInstagramInstalled');
      return isInstalled ?? false;
    } catch (e) {
      debugPrint('[InstagramShareHelper] isInstagramInstalled error: $e');
      return false;
    }
  }

  /// Directly shares the story image to Instagram Stories on iOS.
  /// Sets UIPasteboard items with image bytes and interactive Link Sticker URL.
  static Future<bool> shareToStoriesOnIos({
    required Uint8List pngBytes,
    required String contentUrl,
  }) async {
    if (!Platform.isIOS) return false;
    try {
      final bool? success = await _channel.invokeMethod<bool>(
        'shareToInstagramStories',
        {
          'imageData': pngBytes,
          'contentUrl': contentUrl,
        },
      );
      return success ?? false;
    } catch (e) {
      debugPrint('[InstagramShareHelper] shareToStoriesOnIos error: $e');
      return false;
    }
  }
}
