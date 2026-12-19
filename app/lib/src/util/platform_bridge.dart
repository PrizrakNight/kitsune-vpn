import 'package:flutter/services.dart';

const MethodChannel _channel = MethodChannel('io.github.prizraknight.kitsune/platform');

/// Copies [text] marked as sensitive, so Android hides it in clipboard previews.
///
/// Falls back to a regular copy where the platform channel is unavailable.
Future<void> copySensitive(String text) async {
  try {
    await _channel.invokeMethod<void>('copySensitive', {'text': text});
  } on MissingPluginException {
    await Clipboard.setData(ClipboardData(text: text));
  }
}

/// Opens the system share sheet for [text]; returns `false` where sharing is unavailable.
Future<bool> shareText(String text) async {
  try {
    await _channel.invokeMethod<void>('share', {'text': text});
    return true;
  } on MissingPluginException {
    return false;
  }
}
