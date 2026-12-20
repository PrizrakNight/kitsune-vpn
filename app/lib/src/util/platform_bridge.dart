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

/// Shows or updates the ongoing notification of a long task and keeps the app running in the
/// background until [stopBackgroundTask]. A [progress] from 0 to 1 shows a bar; `null` an endless one.
Future<void> showBackgroundTask({required String title, required String text, double? progress}) async {
  try {
    await _channel.invokeMethod<void>('showTask', {
      'title': title,
      'text': text,
      'progress': progress == null ? -1 : (progress.clamp(0, 1) * 100).round(),
    });
  } on MissingPluginException {
    return;
  }
}

/// Removes the task notification and lets Android stop the app in the background again.
Future<void> stopBackgroundTask() async {
  try {
    await _channel.invokeMethod<void>('stopTask');
  } on MissingPluginException {
    return;
  }
}
