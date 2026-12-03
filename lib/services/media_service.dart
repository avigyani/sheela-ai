import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

/// Photo + video input for Sheela.
///
/// Photo: camera or gallery, downscaled to max 1024px, JPEG quality 80.
/// Video: camera or gallery, max ~50 MB. The vision model cannot watch a
/// video — Sheela extracts 3 frames (start / middle / near-end) and asks
/// about those. This is frame-based understanding, said plainly in the UI.
class MediaService {
  static const int maxVideoBytes = 50 * 1024 * 1024; // ~50 MB
  static const int frameCount = 3;

  static final ImagePicker _picker = ImagePicker();

  /// Pick a photo (camera or gallery). Returns base64 JPEG, or null.
  static Future<String?> pickPhoto(ImageSource source) async {
    final XFile? file = await _picker.pickImage(
      source: source,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 80,
    );
    if (file == null) return null;
    final bytes = await File(file.path).readAsBytes();
    return base64Encode(bytes);
  }

  /// Pick a video (camera or gallery). Returns the picked file, or null.
  /// Rejects files over ~50 MB with a [MediaTooBigException].
  static Future<XFile?> pickVideo(ImageSource source) async {
    final XFile? file = await _picker.pickVideo(
      source: source,
      maxDuration: const Duration(minutes: 3),
    );
    if (file == null) return null;
    final size = await File(file.path).length();
    if (size > maxVideoBytes) {
      throw MediaTooBigException(size);
    }
    return file;
  }

  /// Extract [frameCount] frames from a video file as base64 JPEGs.
  /// Falls back gracefully: if a frame fails, it is skipped; if ALL frames
  /// fail, returns an empty list and the caller falls back to the thumbnail.
  static Future<List<String>> extractFrames(XFile video) async {
    final frames = <String>[];
    // Time positions in ms: 500ms in, 1/3, 2/3 through the clip.
    // video_thumbnail needs a duration; use a probe via the file's
    // metadata is not available, so use fixed spread positions.
    const positionsMs = <int>[500, 5000, 15000];
    for (final ms in positionsMs) {
      try {
        final Uint8List? bytes = await VideoThumbnail.thumbnailData(
          video: video.path,
          imageFormat: ImageFormat.JPEG,
          maxWidth: 640,
          quality: 75,
          timeMs: ms,
        );
        if (bytes != null && bytes.isNotEmpty) {
          frames.add(base64Encode(bytes));
        }
        if (frames.length >= frameCount) break;
      } catch (_) {
        // Skip a failed frame and try the next position.
      }
    }
    return frames;
  }

  /// Single thumbnail (first frame) — fallback when frame extraction fails.
  static Future<String?> thumbnail(XFile video) async {
    try {
      final Uint8List? bytes = await VideoThumbnail.thumbnailData(
        video: video.path,
        imageFormat: ImageFormat.JPEG,
        maxWidth: 640,
        quality: 75,
        timeMs: 500,
      );
      if (bytes == null || bytes.isEmpty) return null;
      return base64Encode(bytes);
    } catch (_) {
      return null;
    }
  }
}

class MediaTooBigException implements Exception {
  MediaTooBigException(this.sizeBytes);
  final int sizeBytes;

  double get sizeMb => sizeBytes / (1024 * 1024);

  @override
  String toString() =>
      'ವಿಡಿಯೋ ತುಂಬಾ ದೊಡ್ಡದಿದೆ (${sizeMb.toStringAsFixed(1)} MB). 50 MB ಗಿಂತ ಚಿಕ್ಕ ವಿಡಿಯೋ ಆಯ್ಕೆ ಮಾಡಿ.';
}
