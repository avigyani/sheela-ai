import 'package:flutter/material.dart';

import '../services/settings_service.dart';

/// Settings: Hugging Face token, model choice, base URL, clear chat.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.onClearChat});

  final VoidCallback onClearChat;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final SettingsService _settings = SettingsService();
  final TextEditingController _tokenController = TextEditingController();
  final TextEditingController _baseUrlController = TextEditingController();

  String _chatModel = SettingsService.defaultChatModel;
  String _visionModel = SettingsService.defaultVisionModel;
  bool _tokenSaved = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final token = await _settings.getToken();
    final chatModel = await _settings.getChatModel();
    final visionModel = await _settings.getVisionModel();
    final baseUrl = await _settings.getBaseUrl();
    if (!mounted) return;
    setState(() {
      _tokenController.text = token ?? '';
      _chatModel = chatModel;
      _visionModel = visionModel;
      _baseUrlController.text = baseUrl;
      _tokenSaved = token != null && token.isNotEmpty;
      _loading = false;
    });
  }

  Future<void> _saveToken() async {
    final token = _tokenController.text.trim();
    if (token.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ಮೊದಲು token ಹಾಕಿ.')),
      );
      return;
    }
    await _settings.setToken(token);
    if (!mounted) return;
    setState(() => _tokenSaved = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Token ಉಳಿಸಲಾಗಿದೆ (ಫೋನ್ ನಲ್ಲೇ ಇರುತ್ತೆ).')),
    );
  }

  Future<void> _saveBaseUrl() async {
    final url = _baseUrlController.text.trim();
    if (url.isEmpty) {
      _baseUrlController.text = SettingsService.defaultBaseUrl;
      return;
    }
    await _settings.setBaseUrl(url);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Base URL ಉಳಿಸಲಾಗಿದೆ.')),
    );
  }

  @override
  void dispose() {
    _tokenController.dispose();
    _baseUrlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: const Text('ಸೆಟ್ಟಿಂಗ್ಸ್')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('ಸೆಟ್ಟಿಂಗ್ಸ್ • Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'API Key',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'ಯಾವ provider ಬಳಸುತ್ತೀರೋ ಅದರ key ಇಲ್ಲಿ ಹಾಕಿ:\n'
            '• Hugging Face — huggingface.co → Settings → Access Tokens ನಲ್ಲಿ fine-grained token ಮಾಡಿ, '
            '"Make calls to Inference Providers" permission ಕೊಡಿ.\n'
            '• Google Gemini — aistudio.google.com → API keys ನಲ್ಲಿ key ಮಾಡಿ, '
            'ಕೆಳಗೆ Base URL ಅನ್ನು https://generativelanguage.googleapis.com/v1beta ಎಂದು ಬದಲಾಯಿಸಿ, '
            'ಮೇಲೆ gemini-4-hydrogen model ಆರಿಸಿ.\n'
            'Key ಫೋನ್ ನಲ್ಲೇ (secure storage) ಇರುತ್ತೆ — AI ಗೆ ಕರೆ ಮಾಡುವಾಗ ಮಾತ್ರ ಹೋಗುತ್ತೆ.',
            style: TextStyle(fontSize: 13, color: Colors.black54),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _tokenController,
            obscureText: true,
            decoration: InputDecoration(
              hintText: 'Key ಇಲ್ಲಿ ಹಾಕಿ',
              border: const OutlineInputBorder(),
              suffixIcon: _tokenSaved
                  ? const Icon(Icons.check_circle, color: Colors.green)
                  : null,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              ElevatedButton.icon(
                onPressed: _saveToken,
                icon: const Icon(Icons.save),
                label: const Text('Token ಉಳಿಸಿ'),
              ),
              const SizedBox(width: 10),
              TextButton(
                onPressed: () async {
                  await _settings.clearToken();
                  _tokenController.clear();
                  if (!mounted) return;
                  setState(() => _tokenSaved = false);
                },
                child: const Text('Token ಅಳಿಸಿ'),
              ),
            ],
          ),
          const Divider(height: 32),
          const Text(
            'Chat Model',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: SettingsService.chatModels.contains(_chatModel)
                ? _chatModel
                : SettingsService.defaultChatModel,
            items: SettingsService.chatModels
                .map((m) => DropdownMenuItem(value: m, child: Text(m, style: const TextStyle(fontSize: 13))))
                .toList(),
            onChanged: (v) async {
              if (v == null) return;
              await _settings.setChatModel(v);
              setState(() => _chatModel = v);
            },
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          const SizedBox(height: 16),
          const Text(
            'Vision Model (ಫೋಟೋ / ವಿಡಿಯೋ)',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: SettingsService.visionModels.contains(_visionModel)
                ? _visionModel
                : SettingsService.defaultVisionModel,
            items: SettingsService.visionModels
                .map((m) => DropdownMenuItem(value: m, child: Text(m, style: const TextStyle(fontSize: 13))))
                .toList(),
            onChanged: (v) async {
              if (v == null) return;
              await _settings.setVisionModel(v);
              setState(() => _visionModel = v);
            },
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          const Divider(height: 32),
          const Text(
            'Base URL',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'Default: Hugging Face router. ಬೇರೆ provider ಬಳಸಬೇಕಾದರೆ ಇಲ್ಲಿ ಬದಲಾಯಿಸಿ —\n'
            '• Google Gemini (native): https://generativelanguage.googleapis.com/v1beta — '
            'ಮೇಲೆ gemini-4-hydrogen model ಆರಿಸಿ.\n'
            '• Groq direct: https://api.groq.com/openai/v1.',
            style: TextStyle(fontSize: 13, color: Colors.black54),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _baseUrlController,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: _saveBaseUrl,
            icon: const Icon(Icons.save),
            label: const Text('Base URL ಉಳಿಸಿ'),
          ),
          const Divider(height: 32),
          const Text(
            'Chat',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () {
              widget.onClearChat();
              Navigator.of(context).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Chat ಅಳಿಸಲಾಗಿದೆ.')),
              );
            },
            icon: const Icon(Icons.delete_outline),
            label: const Text('Chat ಇತಿಹಾಸ ಅಳಿಸಿ'),
          ),
          const SizedBox(height: 24),
          const Text(
            'Sheela v1.0 — Phase 1\n'
            'Chat • Search • PDF summary • Alarm • Photo • Video • Voice\n'
            'Token ಎಂದಿಗೂ repo / chat ನಲ್ಲಿ ಹೋಗುವುದಿಲ್ಲ.',
            style: TextStyle(fontSize: 12, color: Colors.black45),
          ),
        ],
      ),
    );
  }
}
