import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../models/chat_message.dart';
import '../services/alarm_service.dart';
import '../services/hf_service.dart';
import '../services/media_service.dart';
import '../services/pdf_service.dart';
import '../services/search_service.dart';
import '../services/settings_service.dart';
import 'settings_screen.dart';

/// Sheela — main chat screen (Phase 1).
///
/// Chat (HF Inference Providers) • Web search (DuckDuckGo) • PDF summary •
/// Alarm (system clock intent) • Photo (vision) • Video frames (vision) •
/// Voice input (on-device speech-to-text).
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final SettingsService _settings = SettingsService();
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final stt.SpeechToText _speech = stt.SpeechToText();

  final List<ChatMessage> _messages = [];
  bool _busy = false;
  bool _listening = false;
  bool _hasToken = false;
  SearchResult? _lastSearch;

  @override
  void initState() {
    super.initState();
    _messages.add(ChatMessage(
      role: 'assistant',
      text: 'ನಮಸ್ಕಾರ! ನಾನು ಶೀಲಾ 🙏\n'
          'ನನ್ನ ಜೊತೆ ಮಾತಾಡಿ, ಫೋಟೋ/ವಿಡಿಯೋ ಬಗ್ಗೆ ಕೇಳಿ, PDF ಸಾರಾಂಶ ಮಾಡಿಸಿ, '
          'ವೆಬ್ ಹುಡುಕಿ, ಅಥವಾ ಅಲಾರಾಂ ಇಡಿ.\n\n'
          'ಮೊದಲು Settings ನಲ್ಲಿ ನಿಮ್ಮ Hugging Face token ಹಾಕಿ — '
          'token ಇಲ್ಲದೆ ನಾನು ಉತ್ತರಿಸುವುದಿಲ್ಲ.',
    ));
    _refreshTokenState();
  }

  Future<void> _refreshTokenState() async {
    final token = await _settings.getToken();
    if (!mounted) return;
    setState(() => _hasToken = token != null && token.isNotEmpty);
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<HfService?> _hfService() async {
    final token = await _settings.getToken();
    if (token == null || token.isEmpty) return null;
    return HfService(
      baseUrl: await _settings.getBaseUrl(),
      token: token,
      chatModel: await _settings.getChatModel(),
      visionModel: await _settings.getVisionModel(),
    );
  }

  void _addMessage(ChatMessage m) {
    setState(() => _messages.add(m));
    _scrollToBottom();
  }

  Future<void> _sendText(String text, {List<String>? images, String? label}) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty && (images == null || images.isEmpty)) return;
    _inputController.clear();
    _addMessage(ChatMessage(
      role: 'user',
      text: trimmed.isEmpty ? '(ಫೋಟೋ / ವಿಡಿಯೋ)' : trimmed,
      imageBase64List: images,
      attachmentLabel: label,
    ));
    final svc = await _hfService();
    if (svc == null) {
      _addMessage(ChatMessage(
        role: 'assistant',
        isError: true,
        text: 'HF token ಇನ್ನೂ ಸೇರಿಸಿಲ್ಲ. Settings (⚙️) ತೆರೆದು ನಿಮ್ಮ Hugging Face token ಹಾಕಿ, ಆಮೇಲೆ ಮತ್ತೆ ಕೇಳಿ.',
      ));
      return;
    }
    setState(() => _busy = true);
    try {
      final reply = (images != null && images.isNotEmpty)
          ? await svc.chatWithImages(userText: trimmed, imageBase64List: images)
          : await svc.chat(_messages, trimmed);
      _addMessage(ChatMessage(role: 'assistant', text: reply));
    } on HfException catch (e) {
      _addMessage(ChatMessage(role: 'assistant', isError: true, text: e.message));
    } catch (e) {
      _addMessage(ChatMessage(
        role: 'assistant',
        isError: true,
        text: 'ಏನೋ ತಪ್ಪಾಯಿತು. ಮತ್ತೆ ಪ್ರಯತ್ನಿಸಿ.\n($e)',
      ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------- Voice input ----------

  Future<void> _toggleListening() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    final available = await _speech.initialize();
    if (!available) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ಮೈಕ್ ಲಭ್ಯವಿಲ್ಲ — microphone permission ಕೊಡಿ.')),
      );
      return;
    }
    setState(() => _listening = true);
    await _speech.listen(
      onResult: (result) {
        _inputController.text = result.recognizedWords;
        if (result.finalResult) {
          _speech.stop();
          if (mounted) setState(() => _listening = false);
        }
      },
      listenOptions: stt.SpeechListenOptions(partialResults: true),
    );
  }

  // ---------- Photo / Video ----------

  Future<void> _pickMedia({required bool isVideo}) async {
    final source = await _chooseSource(isVideo ? 'ವಿಡಿಯೋ' : 'ಫೋಟೋ');
    if (source == null) return;
    try {
      if (!isVideo) {
        final b64 = await MediaService.pickPhoto(source);
        if (b64 == null) return;
        final question = _inputController.text.trim().isEmpty
            ? 'ಈ ಫೋಟೋದಲ್ಲಿ ಏನಿದೆ? ಕನ್ನಡದಲ್ಲಿ ವಿವರಿಸು.'
            : _inputController.text.trim();
        await _sendText(question, images: [b64], label: '📷 ಫೋಟೋ');
        return;
      }
      final video = await MediaService.pickVideo(source);
      if (video == null) return;
      _addMessage(ChatMessage(
        role: 'assistant',
        text: '🎬 ವಿಡಿಯೋ ಸಿಕ್ತು — frames ತೆಗೆದು ನೋಡುತ್ತಿದ್ದೇನೆ...',
      ));
      var frames = await MediaService.extractFrames(video);
      var frameLabel = '🎬 ವಿಡಿಯೋ (${frames.length} frames)';
      if (frames.isEmpty) {
        final thumb = await MediaService.thumbnail(video);
        if (thumb != null) {
          frames = [thumb];
          frameLabel = '🎬 ವಿಡಿಯೋ (1 frame ಮಾತ್ರ)';
        } else {
          _addMessage(ChatMessage(
            role: 'assistant',
            isError: true,
            text: 'ವಿಡಿಯೋದಿಂದ frame ತೆಗೆಯಲಾಗಲಿಲ್ಲ. ಬೇರೆ ವಿಡಿಯೋ try ಮಾಡಿ.',
          ));
          return;
        }
      }
      final question = _inputController.text.trim().isEmpty
          ? 'ಈ ವಿಡಿಯೋದಲ್ಲಿ ಏನಾಗುತ್ತಿದೆ? ಕನ್ನಡದಲ್ಲಿ ವಿವರಿಸು.'
          : _inputController.text.trim();
      await _sendText(question, images: frames, label: frameLabel);
      _addMessage(ChatMessage(
        role: 'assistant',
        text:
            'ℹ️ ವಿಡಿಯೋದ frames ನೋಡಿ ಉತ್ತರಿಸಿದೆ — ಪೂರ್ತಿ ವಿಡಿಯೋ ಅರ್ಥವಲ್ಲ, ಕೆಲವು frames ಮಾತ್ರ.',
      ));
    } on MediaTooBigException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ಮೀಡಿಯಾ ತೆರೆಯಲಾಗಲಿಲ್ಲ: $e')),
      );
    }
  }

  Future<ImageSource?> _chooseSource(String what) async {
    return showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: Text('ಕ್ಯಾಮೆರಾದಿಂದ $what'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: Text('ಗ್ಯಾಲರಿಯಿಂದ $what ಆರಿಸಿ'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- PDF ----------

  Future<void> _pickPdfAndSummarize() async {
    try {
      final picked = await PdfService.pickPdf();
      if (picked == null) return;
      _addMessage(ChatMessage(
        role: 'user',
        text: 'ಈ PDF ನ ಸಾರಾಂಶ ಮಾಡು.',
        attachmentLabel: '📄 ${picked.name}',
      ));
      final svc = await _hfService();
      if (svc == null) {
        _addMessage(ChatMessage(
          role: 'assistant',
          isError: true,
          text: 'HF token ಇನ್ನೂ ಸೇರಿಸಿಲ್ಲ. Settings ನಲ್ಲಿ token ಹಾಕಿ.',
        ));
        return;
      }
      setState(() => _busy = true);
      try {
        final text = await PdfService.extractText(picked.path);
        if (text.isEmpty) {
          _addMessage(ChatMessage(
            role: 'assistant',
            isError: true,
            text: 'ಈ PDF ನಿಂದ ಬರಹ ಓದಲಾಗಲಿಲ್ಲ — ಬಹುಶಃ ಇದು scanned image PDF. ಬೇರೆ PDF try ಮಾಡಿ.',
          ));
          return;
        }
        final clipped = text.length > PdfService.maxCharsForModel
            ? text.substring(0, PdfService.maxCharsForModel)
            : text;
        final reply = await svc.chat([], 'Summarize this document briefly in Kannada '
            '(if the document is in another language, summarize in that language). '
            'Document text:\n\n$clipped');
        _addMessage(ChatMessage(role: 'assistant', text: reply));
      } on HfException catch (e) {
        _addMessage(ChatMessage(role: 'assistant', isError: true, text: e.message));
      } catch (e) {
        _addMessage(ChatMessage(
          role: 'assistant',
          isError: true,
          text: 'PDF ಓದಲಾಗಲಿಲ್ಲ: $e',
        ));
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('PDF ಆಯ್ಕೆ ವಿಫಲವಾಯಿತು: $e')),
      );
    }
  }

  // ---------- Search ----------

  Future<void> _askSearch() async {
    final queryController = TextEditingController();
    final query = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ವೆಬ್ ಹುಡುಕಾಟ'),
        content: TextField(
          controller: queryController,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'ಏನು ಹುಡುಕಬೇಕು?'),
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('ರದ್ದು'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(queryController.text),
            child: const Text('ಹುಡುಕು'),
          ),
        ],
      ),
    );
    if (query == null || query.trim().isEmpty) return;
    _addMessage(ChatMessage(role: 'user', text: '🔍 ಹುಡುಕು: ${query.trim()}'));
    try {
      final result = await SearchService.search(query.trim());
      if (result.isEmpty) {
        _addMessage(ChatMessage(
          role: 'assistant',
          text: '"${query.trim()}" ಬಗ್ಗೆ ಏನೂ ಸಿಗಲಿಲ್ಲ. ಬೇರೆ ಪದಗಳಲ್ಲಿ ಹುಡುಕಿ ನೋಡಿ.',
        ));
        return;
      }
      setState(() => _lastSearch = result);
      final buf = StringBuffer('🔍 **${result.query}** — ಹುಡುಕಾಟದ ಫಲಿತಾಂಶ:\n\n');
      if (result.abstractText.isNotEmpty) {
        buf.writeln(result.abstractText);
        buf.writeln();
      }
      for (final t in result.topics) {
        buf.writeln('• ${t.text}');
      }
      buf.writeln('\nಕೆಳಗಿನ "ಸಾರಾಂಶ ಕೇಳು" ಒತ್ತಿದರೆ ಇದನ್ನು ಕನ್ನಡದಲ್ಲಿ ಸಾರಾಂಶ ಮಾಡುತ್ತೇನೆ.');
      _addMessage(ChatMessage(role: 'assistant', text: buf.toString()));
    } catch (e) {
      _addMessage(ChatMessage(
        role: 'assistant',
        isError: true,
        text: 'ಹುಡುಕಾಟ ವಿಫಲವಾಯಿತು: $e',
      ));
    }
  }

  Future<void> _summarizeSearch() async {
    final result = _lastSearch;
    if (result == null) return;
    setState(() => _lastSearch = null);
    final svc = await _hfService();
    if (svc == null) {
      _addMessage(ChatMessage(
        role: 'assistant',
        isError: true,
        text: 'HF token ಇನ್ನೂ ಸೇರಿಸಿಲ್ಲ. Settings ನಲ್ಲಿ token ಹಾಕಿ.',
      ));
      return;
    }
    setState(() => _busy = true);
    try {
      final reply = await svc.chat(
        [],
        'Summarize these web search results in Kannada, briefly and clearly:\n\n${result.asContext}',
      );
      _addMessage(ChatMessage(role: 'assistant', text: reply));
    } on HfException catch (e) {
      _addMessage(ChatMessage(role: 'assistant', isError: true, text: e.message));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------- Alarm ----------

  Future<void> _askAlarm() async {
    final labelController = TextEditingController(text: 'Sheela Alarm');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      helpText: 'ಅಲಾರಾಂ ಸಮಯ ಆರಿಸಿ',
    );
    if (picked == null) return;
    if (!mounted) return;
    final label = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ಅಲಾರಾಂ'),
        content: TextField(
          controller: labelController,
          decoration: const InputDecoration(hintText: 'ಅಲಾರಾಂ ಹೆಸರು'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('ರದ್ದು'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(labelController.text),
            child: const Text('ಅಲಾರಾಂ ಇಡಿ'),
          ),
        ],
      ),
    );
    if (label == null) return;
    try {
      await AlarmService.setAlarm(time: picked, label: label);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ಅಲಾರಾಂ app ತೆರೆಯಿತು — ಅಲ್ಲಿ ✓ ಒತ್ತಿ ಉಳಿಸಿ.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ಅಲಾರಾಂ ಇಡಲಾಗಲಿಲ್ಲ: $e')),
      );
    }
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ಶೀಲಾ', style: TextStyle(fontWeight: FontWeight.bold)),
            Text('Sheela • AI ಸಹಾಯಕಿ', style: TextStyle(fontSize: 12)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'ಸೆಟ್ಟಿಂಗ್ಸ್',
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(
                    onClearChat: () => setState(() => _messages.clear()),
                  ),
                ),
              );
              _refreshTokenState();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (!_hasToken)
            MaterialBanner(
              content: const Text('HF token ಇನ್ನೂ ಸೇರಿಸಿಲ್ಲ — ಚಾಟ್ ಮಾಡಲು token ಬೇಕು.'),
              leading: const Icon(Icons.key, color: Colors.orange),
              actions: [
                TextButton(
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => SettingsScreen(
                          onClearChat: () => setState(() => _messages.clear()),
                        ),
                      ),
                    );
                    _refreshTokenState();
                  },
                  child: const Text('Settings ತೆರೆ'),
                ),
              ],
            ),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(12),
              itemCount: _messages.length + (_busy ? 1 : 0),
              itemBuilder: (ctx, i) {
                if (_busy && i == _messages.length) {
                  return const Align(
                    alignment: Alignment.centerLeft,
                    child: Card(
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('ಶೀಲಾ ಯೋಚಿಸುತ್ತಿದ್ದಾಳೆ...'),
                      ),
                    ),
                  );
                }
                return _bubble(_messages[i]);
              },
            ),
          ),
          if (_lastSearch != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              color: Colors.teal.shade50,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '🔍 "${_lastSearch!.query}" — ಸಾರಾಂಶ ಬೇಕಾ?',
                      style: const TextStyle(fontSize: 13),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: _summarizeSearch,
                    child: const Text('ಸಾರಾಂಶ ಕೇಳು'),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() => _lastSearch = null),
                  ),
                ],
              ),
            ),
          _actionRow(),
          _inputRow(),
        ],
      ),
    );
  }

  Widget _bubble(ChatMessage m) {
    final isUser = m.isUser;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        decoration: BoxDecoration(
          color: m.isError
              ? Colors.red.shade50
              : isUser
                  ? Colors.teal.shade700
                  : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: m.isError
              ? Border.all(color: Colors.red.shade200)
              : isUser
                  ? null
                  : Border.all(color: Colors.grey.shade300),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (m.attachmentLabel != null)
              Text(
                m.attachmentLabel!,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isUser ? Colors.teal.shade100 : Colors.black54,
                ),
              ),
            if (m.imageBase64List != null && m.imageBase64List!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.memory(
                    base64Decode(m.imageBase64List!.first),
                    height: 180,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            Text(
              m.text,
              style: TextStyle(
                fontSize: 15,
                color: m.isError
                    ? Colors.red.shade900
                    : isUser
                        ? Colors.white
                        : Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionRow() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          _actionChip(Icons.mic, 'ಮಾತಾಡು', _toggleListening,
              active: _listening),
          _actionChip(Icons.photo_camera, 'ಫೋಟೋ',
              () => _pickMedia(isVideo: false)),
          _actionChip(Icons.videocam, 'ವಿಡಿಯೋ',
              () => _pickMedia(isVideo: true)),
          _actionChip(Icons.picture_as_pdf, 'PDF', _pickPdfAndSummarize),
          _actionChip(Icons.search, 'ಹುಡುಕು', _askSearch),
          _actionChip(Icons.alarm, 'ಅಲಾರಾಂ', _askAlarm),
        ],
      ),
    );
  }

  Widget _actionChip(IconData icon, String label, VoidCallback onTap,
      {bool active = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: ActionChip(
        avatar: Icon(icon, size: 18, color: active ? Colors.white : Colors.teal.shade800),
        label: Text(label),
        backgroundColor: active ? Colors.red.shade400 : Colors.teal.shade50,
        onPressed: _busy ? null : onTap,
      ),
    );
  }

  Widget _inputRow() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 2, 10, 10),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _inputController,
                minLines: 1,
                maxLines: 4,
                decoration: InputDecoration(
                  hintText: _listening
                      ? 'ಕೇಳುತ್ತಿದ್ದೇನೆ... ಮಾತಾಡಿ'
                      : 'ಶೀಲಾಗೆ ಬರೆಯಿರಿ...',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
                onSubmitted: (_) =>
                    _sendText(_inputController.text),
              ),
            ),
            const SizedBox(width: 8),
            CircleAvatar(
              backgroundColor: Colors.teal.shade700,
              child: IconButton(
                icon: const Icon(Icons.send, color: Colors.white),
                onPressed: _busy
                    ? null
                    : () => _sendText(_inputController.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
