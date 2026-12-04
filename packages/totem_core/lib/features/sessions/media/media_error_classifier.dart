import 'package:flutter/services.dart';

/// Known media SDK failures that are safe to handle without treating them as
/// permission, hardware, network, or application errors.
enum MediaErrorKind {
  disposedMediaStreamTrack,
  disposedRtpSender,
  disposedRtpReceiver,
  disposedRtpTransceiver,
  missingVisualizerChannel,
}

/// Classifies only known media lifecycle and visualizer-channel failures.
///
/// Unknown errors return `null` so existing classifiers and reporting retain
/// ownership of them.
MediaErrorKind? classifyMediaError(Object error) {
  if (error case PlatformException(:final code, :final message)) {
    final failure = switch (code) {
      'disposed' || 'track-disposed' => _disposedKind(message),
      'unimplemented' when _hasVisualizerChannel(message) =>
        MediaErrorKind.missingVisualizerChannel,
      _ => _disposedKind(message),
    };
    return failure;
  }
  if (error case MissingPluginException(:final message)) {
    return _hasVisualizerChannel(message)
        ? MediaErrorKind.missingVisualizerChannel
        : null;
  }
  return null;
}

MediaErrorKind? _disposedKind(String? message) {
  if (message == null ||
      !RegExp(r'\bdisposed\b', caseSensitive: false).hasMatch(message)) {
    return null;
  }
  return switch (RegExp(
    r'\b(MediaStreamTrack|RtpSender|RtpReceiver|RtpTransceiver)\b',
  ).firstMatch(message)?.group(1)) {
    'MediaStreamTrack' => MediaErrorKind.disposedMediaStreamTrack,
    'RtpSender' => MediaErrorKind.disposedRtpSender,
    'RtpReceiver' => MediaErrorKind.disposedRtpReceiver,
    'RtpTransceiver' => MediaErrorKind.disposedRtpTransceiver,
    _ => null,
  };
}

bool _hasVisualizerChannel(String? message) =>
    message != null &&
    RegExp(
      r'\bchannel\s+io\.livekit\.audio\.visualizer(?:/eventChannel-[^\s]+)?(?:\s|$)',
    ).hasMatch(message);
