/// A single chat message in Sheela's conversation.
class ChatMessage {
  ChatMessage({
    required this.role,
    required this.text,
    this.imageBase64List,
    this.isError = false,
    this.attachmentLabel,
  });

  /// 'user' | 'assistant' | 'system'
  final String role;

  /// Message text (Kannada / English).
  final String text;

  /// Optional base64 JPEG images attached to a user message (photo / video frames).
  final List<String>? imageBase64List;

  /// True when this bubble shows an error instead of a reply.
  final bool isError;

  /// Short label shown above the bubble, e.g. "📄 bill.pdf" or "🎬 video (3 frames)".
  final String? attachmentLabel;

  bool get isUser => role == 'user';
}
