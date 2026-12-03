import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/chat_message.dart';

/// Talks to an AI chat endpoint — two paths, chosen by the base URL:
///
/// 1. OpenAI-compatible chat-completions (default): Hugging Face Inference
///    Providers router (https://router.huggingface.co/v1/chat/completions)
///    with the user's own HF token. The base URL is configurable in Settings
///    so the same code also works with any other OpenAI-compatible provider
///    (e.g. Groq direct https://api.groq.com/openai/v1).
///
/// 2. Native Google Gemini API: when the base URL contains
///    generativelanguage.googleapis.com, requests go to
///    {baseUrl}/models/{model}:generateContent with the x-goog-api-key
///    header (a free Google AI Studio key). Verified working from this VM
///    (Dec 2026): gemini-4-hydrogen answered in 2.6s, while Gemini's
///    OpenAI-compatible endpoint (/v1beta/openai/chat/completions) timed out
///    twice from here — hence the native path.
///
/// IMPORTANT (verified against HF's pricing page, Dec 2026): a FREE Hugging
/// Face account has NO monthly Inference Providers credits — requests return
/// HTTP 402 unless credits were purchased or the account is PRO. The app
/// surfaces that error plainly instead of pretending the call worked.
class HfService {
  HfService({
    required this.baseUrl,
    required this.token,
    required this.chatModel,
    required this.visionModel,
  });

  final String baseUrl;
  final String token;
  final String chatModel;
  final String visionModel;

  static const String systemPrompt =
      'You are Sheela (ಶೀಲಾ), a helpful AI assistant on the user\'s phone. '
      'Answer in the same language the user writes in — Kannada (Kannada script) '
      'if they write in Kannada, otherwise English. Keep answers concise and clear. '
      'If the user asks you to do something on the phone that you cannot do '
      'yourself (for example reading WhatsApp messages or recording calls), '
      'say so honestly in one line and offer the closest thing you can do.';

  /// True when the base URL points at Google's Gemini API.
  bool get _isGemini => baseUrl.contains('generativelanguage.googleapis.com');

  /// Gemini API root: the base URL with a trailing /openai (if the user
  /// pasted the OpenAI-compatible URL) and trailing slashes removed.
  String get _geminiRoot => baseUrl
      .replaceAll(RegExp(r'/openai/?$'), '')
      .replaceAll(RegExp(r'/+$'), '');

  Uri get _chatUrl => Uri.parse('$baseUrl/chat/completions');

  Map<String, String> get _headers => {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      };

  Map<String, String> get _geminiHeaders => {
        'x-goog-api-key': token,
        'Content-Type': 'application/json',
      };

  /// Plain text chat. Sends the last few messages as context.
  Future<String> chat(List<ChatMessage> history, String userText) async {
    if (_isGemini) {
      final contents = <Map<String, dynamic>>[];
      final recent = history.length > 10 ? history.sublist(history.length - 10) : history;
      for (final m in recent) {
        if (m.role == 'system') continue;
        // Gemini roles are only "user" and "model".
        contents.add({
          'role': m.role == 'assistant' ? 'model' : 'user',
          'parts': [
            {'text': m.text},
          ],
        });
      }
      contents.add({
        'role': 'user',
        'parts': [
          {'text': userText},
        ],
      });
      return _postGemini(contents, chatModel);
    }
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
    ];
    // Keep context small: system + last 10 messages.
    final recent = history.length > 10 ? history.sublist(history.length - 10) : history;
    for (final m in recent) {
      if (m.role == 'system') continue;
      messages.add({'role': m.role, 'content': m.text});
    }
    messages.add({'role': 'user', 'content': userText});
    return _post(messages, chatModel);
  }

  /// Chat with images (photo, or video frames). Images are base64 JPEGs.
  Future<String> chatWithImages({
    required String userText,
    required List<String> imageBase64List,
  }) async {
    if (_isGemini) {
      final parts = <Map<String, dynamic>>[
        {'text': userText},
        for (final b64 in imageBase64List)
          {
            'inlineData': {'mimeType': 'image/jpeg', 'data': b64},
          },
      ];
      final contents = <Map<String, dynamic>>[
        {
          'role': 'user',
          'parts': parts,
        },
      ];
      return _postGemini(contents, visionModel);
    }
    final content = <Map<String, dynamic>>[
      {'type': 'text', 'text': userText},
      for (final b64 in imageBase64List)
        {
          'type': 'image_url',
          'image_url': {'url': 'data:image/jpeg;base64,$b64'},
        },
    ];
    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
      {'role': 'user', 'content': content},
    ];
    return _post(messages, visionModel);
  }

  /// Native Gemini generateContent call.
  Future<String> _postGemini(
    List<Map<String, dynamic>> contents,
    String model,
  ) async {
    final url = Uri.parse('$_geminiRoot/models/$model:generateContent');
    final http.Response res;
    try {
      res = await http
          .post(
            url,
            headers: _geminiHeaders,
            body: jsonEncode({
              'contents': contents,
              'systemInstruction': {
                'parts': [
                  {'text': systemPrompt},
                ],
              },
              'generationConfig': {
                'maxOutputTokens': 1024,
                'temperature': 0.7,
              },
            }),
          )
          .timeout(const Duration(seconds: 120));
    } on Exception catch (e) {
      throw HfException(
        'ಇಂಟರ್ನೆಟ್ ಸಂಪರ್ಕ ಸಿಗಲಿಲ್ಲ. ನೆಟ್ ಚೆಕ್ ಮಾಡಿ ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ.\n($e)',
      );
    }

    if (res.statusCode == 200) {
      final Map<String, dynamic> data = jsonDecode(res.body);
      final candidates = data['candidates'] as List<dynamic>?;
      if (candidates == null || candidates.isEmpty) {
        final blockReason =
            (data['promptFeedback'] as Map<String, dynamic>?)?['blockReason']
                ?.toString();
        throw HfException(
          blockReason != null
              ? 'ಈ ಪ್ರಶ್ನೆಗೆ ಉತ್ತರ ಕೊಡಲು model ನಿರಾಕರಿಸಿದೆ ($blockReason). ಬೇರೆ ರೀತಿ ಕೇಳಿ.'
              : 'ಮಾದರಿಯಿಂದ ಉತ್ತರ ಬರಲಿಲ್ಲ. ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ.',
        );
      }
      final content =
          (candidates[0] as Map<String, dynamic>)['content']
              as Map<String, dynamic>?;
      final parts = content?['parts'] as List<dynamic>?;
      final text = (parts ?? [])
          .map((p) => (p as Map<String, dynamic>)['text']?.toString() ?? '')
          .join()
          .trim();
      if (text.isNotEmpty) return text;
      final finishReason =
          (candidates[0] as Map<String, dynamic>)['finishReason']?.toString();
      throw HfException(
        finishReason == 'SAFETY'
            ? 'ಈ ಪ್ರಶ್ನೆಗೆ ಉತ್ತರ ಕೊಡಲು model ನಿರಾಕರಿಸಿದೆ (safety). ಬೇರೆ ರೀತಿ ಕೇಳಿ.'
            : 'ಮಾದರಿಯಿಂದ ಖಾಲಿ ಉತ್ತರ ಬಂತು. ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ.',
      );
    }

    throw HfException(_friendlyError(res.statusCode, res.body, isGemini: true));
  }

  Future<String> _post(List<Map<String, dynamic>> messages, String model) async {
    final http.Response res;
    try {
      res = await http
          .post(
            _chatUrl,
            headers: _headers,
            body: jsonEncode({
              'model': model,
              'messages': messages,
              'max_tokens': 1024,
              'temperature': 0.7,
              'stream': false,
            }),
          )
          .timeout(const Duration(seconds: 120));
    } on Exception catch (e) {
      throw HfException(
        'ಇಂಟರ್ನೆಟ್ ಸಂಪರ್ಕ ಸಿಗಲಿಲ್ಲ. ನೆಟ್ ಚೆಕ್ ಮಾಡಿ ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ.\n($e)',
      );
    }

    if (res.statusCode == 200) {
      final Map<String, dynamic> data = jsonDecode(res.body);
      final choices = data['choices'] as List<dynamic>?;
      if (choices == null || choices.isEmpty) {
        throw const HfException('ಮಾದರಿಯಿಂದ ಉತ್ತರ ಬರಲಿಲ್ಲ. ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ.');
      }
      final message = choices[0]['message'] as Map<String, dynamic>?;
      final content = message?['content'];
      if (content is String && content.trim().isNotEmpty) {
        return content.trim();
      }
      throw const HfException('ಮಾದರಿಯಿಂದ ಖಾಲಿ ಉತ್ತರ ಬಂತು. ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ.');
    }

    throw HfException(_friendlyError(res.statusCode, res.body));
  }

  String _friendlyError(int code, String body, {bool isGemini = false}) {
    var detail = '';
    try {
      final Map<String, dynamic> data = jsonDecode(body);
      final err = data['error'];
      if (err is Map<String, dynamic>) {
        detail = err['message']?.toString() ?? '';
      } else if (err != null) {
        detail = err.toString();
      }
    } catch (_) {
      detail = body.length > 200 ? body.substring(0, 200) : body;
    }
    if (isGemini) {
      switch (code) {
        case 400:
          return 'Gemini ಕರೆ ತಪ್ಪಾಗಿದೆ (400). Model ಹೆಸರು ಅಥವಾ key ಚೆಕ್ ಮಾಡಿ. ${detail.isEmpty ? '' : detail}';
        case 401:
        case 403:
          return 'Google AI Studio key ಸರಿಯಿಲ್ಲ ಅಥವಾ ಅವಧಿ ಮುಗಿದಿದೆ ($code). Settings ನಲ್ಲಿ ಹೊಸ key ಹಾಕಿ.';
        case 404:
          return 'ಈ model ಈಗ ಲಭ್ಯವಿಲ್ಲ (404). Settings ನಲ್ಲಿ ಬೇರೆ model ಆರಿಸಿ.';
        case 429:
          return 'Free tier ದಿನದ ಮಿತಿ ಮುಗಿದಿದೆ (429). ನಾಳೆ ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ, '
              'ಅಥವಾ Settings ನಲ್ಲಿ ಬೇರೆ model ಆರಿಸಿ.';
        default:
          return 'AI ಕರೆ ವಿಫಲವಾಯಿತು (HTTP $code). ${detail.isEmpty ? 'ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ.' : detail}';
      }
    }
    switch (code) {
      case 401:
        return 'Token ಸರಿಯಿಲ್ಲ ಅಥವಾ ಅವಧಿ ಮುಗಿದಿದೆ (401). Settings ನಲ್ಲಿ ಹೊಸ Hugging Face token ಹಾಕಿ.';
      case 402:
        return 'Hugging Face free account ಗೆ Inference credits ಇಲ್ಲ (402). '
            'huggingface.co/settings/billing ನಲ್ಲಿ credits ತೆಗೆದುಕೊಳ್ಳಿ, PRO ಗೆ ಹೋಗಿ, '
            'ಅಥವಾ Settings ನಲ್ಲಿ Base URL ಬದಲಾಯಿಸಿ (ಉದಾ: ಬೇರೆ provider).';
      case 404:
        return 'ಈ model ಈಗ ಲಭ್ಯವಿಲ್ಲ (404). Settings ನಲ್ಲಿ ಬೇರೆ model ಆರಿಸಿ.';
      case 429:
        return 'ತುಂಬಾ ವೇಗವಾಗಿ ಕೇಳಿದ್ದೀರಿ (429). ಒಂದು ನಿಮಿಷ ಕಾಯ್ದು ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ, '
            'ಅಥವಾ Settings ನಲ್ಲಿ ಬೇರೆ model ಆರಿಸಿ.';
      default:
        return 'AI ಕರೆ ವಿಫಲವಾಯಿತು (HTTP $code). ${detail.isEmpty ? 'ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ.' : detail}';
    }
  }
}

class HfException implements Exception {
  const HfException(this.message);
  final String message;

  @override
  String toString() => message;
}
