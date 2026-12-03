import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// On-device settings for Sheela.
///
/// The provider key (Hugging Face token, or a Google AI Studio key when the
/// base URL points at Google) is stored in secure storage (Android Keystore)
/// and never leaves the phone except as the Authorization header when calling
/// the provider. Model choice and base URL live in normal preferences.
class SettingsService {
  static const _tokenKey = 'hf_token';
  static const _chatModelKey = 'chat_model';
  static const _visionModelKey = 'vision_model';
  static const _baseUrlKey = 'base_url';

  static const String defaultBaseUrl = 'https://router.huggingface.co/v1';

  /// Chat models available on the Hugging Face Inference Providers router
  /// (OpenAI-compatible /v1/chat/completions). Verified against HF docs
  /// (huggingface.co/docs/inference-providers, Dec 2026).
  /// 'gemini-4-hydrogen' is Google's fast Gemini 4 model — it works when the
  /// base URL below is pointed at Google AI Studio's OpenAI-compatible
  /// endpoint (https://generativelanguage.googleapis.com/v1beta/openai)
  /// with a free AI Studio key pasted in Settings.
  static const List<String> chatModels = [
    'meta-llama/Llama-3.1-8B-Instruct',
    'Qwen/Qwen2.5-7B-Instruct',
    'deepseek-ai/DeepSeek-V4.1-Flash',
    'gemini-4-hydrogen',
  ];

  /// Vision-capable chat models (same endpoint, image_url content parts).
  /// Gemini 4 Hydrogen is multimodal (text/image/video/audio/PDF in),
  /// so it works here too with the Google base URL + AI Studio key.
  static const List<String> visionModels = [
    'meta-llama/Llama-3.2-11B-Vision-Instruct',
    'Qwen/Qwen2-VL-7B-Instruct',
    'gemini-4-hydrogen',
  ];

  static const String defaultChatModel = 'meta-llama/Llama-3.1-8B-Instruct';
  static const String defaultVisionModel =
      'meta-llama/Llama-3.2-11B-Vision-Instruct';

  final FlutterSecureStorage _secure = const FlutterSecureStorage();

  Future<String?> getToken() => _secure.read(key: _tokenKey);

  Future<void> setToken(String token) =>
      _secure.write(key: _tokenKey, value: token.trim());

  Future<void> clearToken() => _secure.delete(key: _tokenKey);

  Future<String> getChatModel() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_chatModelKey) ?? defaultChatModel;
  }

  Future<void> setChatModel(String model) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_chatModelKey, model);
  }

  Future<String> getVisionModel() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_visionModelKey) ?? defaultVisionModel;
  }

  Future<void> setVisionModel(String model) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_visionModelKey, model);
  }

  Future<String> getBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final url = prefs.getString(_baseUrlKey) ?? defaultBaseUrl;
    return url.trim().replaceAll(RegExp(r'/+$'), '');
  }

  Future<void> setBaseUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_baseUrlKey, url.trim());
  }
}
