import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:url_launcher/url_launcher.dart';

void main() => runApp(const JarvisApp());

class JarvisApp extends StatelessWidget {
  const JarvisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'JARVIS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF050B16),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF20C8FF),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const JarvisHome(),
    );
  }
}

class ChatMessage {
  ChatMessage(this.text, this.fromUser);
  final String text;
  final bool fromUser;
}

class JarvisHome extends StatefulWidget {
  const JarvisHome({super.key});

  @override
  State<JarvisHome> createState() => _JarvisHomeState();
}

class _JarvisHomeState extends State<JarvisHome> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _speech = stt.SpeechToText();
  final _tts = FlutterTts();
  final List<ChatMessage> _messages = [
    ChatMessage("Hello! I am JARVIS. How may I help you?", false),
  ];

  bool _listening = false;
  bool _busy = false;
  bool _speakReplies = true;
  bool _onlineMode = true;
  String _endpoint = 'https://api.openai.com/v1/chat/completions';
  String _model = 'gpt-4o-mini';
  String _apiKey = '';
  double _voicePitch = 0.78;
  double _voiceRate = 0.42;
  String _voiceName = '';
  List<Map<String, String>> _availableVoices = [];

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _tts.setLanguage('en-US');
    _tts.setSpeechRate(_voiceRate);
    _tts.setPitch(_voicePitch);
    _loadVoiceOptions();
  }

  Future<void> _loadSettings() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _endpoint = p.getString('endpoint') ?? _endpoint;
      _model = p.getString('model') ?? _model;
      _apiKey = p.getString('apiKey') ?? '';
      _onlineMode = p.getBool('onlineMode') ?? true;
      _speakReplies = p.getBool('speakReplies') ?? true;
      _voicePitch = p.getDouble('voicePitch') ?? 0.78;
      _voiceRate = p.getDouble('voiceRate') ?? 0.42;
      _voiceName = p.getString('voiceName') ?? '';
    });
  }

  Future<void> _loadVoiceOptions() async {
    try {
      final voices = await _tts.getVoices;
      final options = <Map<String, String>>[];
      if (voices is List) {
        for (final item in voices) {
          if (item is Map) {
            final name = (item['name'] ?? '').toString();
            final locale = (item['locale'] ?? '').toString();
            if (name.isNotEmpty && (locale.toLowerCase().startsWith('en') || locale.isEmpty)) {
              options.add({'name': name, 'locale': locale});
            }
          }
        }
      }
      if (!mounted) return;
      setState(() => _availableVoices = options);
      if (_voiceName.isNotEmpty && options.any((v) => v['name'] == _voiceName)) {
        final selected = options.firstWhere((v) => v['name'] == _voiceName);
        await _tts.setVoice({'name': selected['name']!, 'locale': selected['locale']!});
      }
    } catch (_) {
      // Voice availability depends on the Android text-to-speech engine.
    }
  }

  Future<void> _applyVoice() async {
    await _tts.setLanguage('en-US');
    await _tts.setSpeechRate(_voiceRate);
    await _tts.setPitch(_voicePitch);
    if (_voiceName.isNotEmpty) {
      final matches = _availableVoices.where((v) => v['name'] == _voiceName);
      if (matches.isNotEmpty) {
        final v = matches.first;
        await _tts.setVoice({'name': v['name']!, 'locale': v['locale']!});
      }
    }
  }

  Future<void> _saveSettings() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('endpoint', _endpoint);
    await p.setString('model', _model);
    await p.setString('apiKey', _apiKey);
    await p.setBool('onlineMode', _onlineMode);
    await p.setBool('speakReplies', _speakReplies);
    await p.setDouble('voicePitch', _voicePitch);
    await p.setDouble('voiceRate', _voiceRate);
    await p.setString('voiceName', _voiceName);
  }

  Future<void> _say(String text) async {
    if (_speakReplies) {
      await _tts.stop();
      await _tts.speak(text);
    }
  }

  void _addMessage(String text, bool fromUser) {
    setState(() => _messages.add(ChatMessage(text, fromUser)));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _startListening() async {
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    final available = await _speech.initialize(
      onStatus: (status) {
        if (status == 'done' || status == 'notListening') {
          if (mounted) setState(() => _listening = false);
        }
      },
      onError: (error) {
        if (mounted) {
          setState(() => _listening = false);
          _addMessage('Microphone error: ${error.errorMsg}', false);
        }
      },
    );
    if (!available) {
      _addMessage(
        'Speech recognition is unavailable. Check microphone permission and your Android speech service.',
        false,
      );
      return;
    }
    setState(() => _listening = true);
    await _speech.listen(
      onResult: (result) {
        setState(() => _input.text = result.recognizedWords);
        if (result.finalResult) {
          final text = result.recognizedWords.trim();
          setState(() => _listening = false);
          if (text.isNotEmpty) _send(text);
        }
      },
      listenFor: const Duration(seconds: 30),
      pauseFor: const Duration(seconds: 3),
    );
  }

  Future<String?> _offlineCommand(String raw) async {
    final q = raw.toLowerCase().trim();
    final now = DateTime.now();

    if (q.contains('what time') || q == 'time' || q.contains('current time')) {
      final t = TimeOfDay.now().format(context);
      return 'The time is $t.';
    }
    if (q.contains('what date') || q.contains('today date') || q == 'date') {
      return 'Today is ${now.day}/${now.month}/${now.year}.';
    }
    if (q == 'hello' || q == 'hi' || q.contains('hey jarvis')) {
      return 'Hello! I am online and ready, or I can help with basic offline commands.';
    }
    if (q.contains('who are you')) {
      return 'I am JARVIS, your personal assistant.';
    }
    if (q.contains('help') || q.contains('what can you do')) {
      return 'Offline, I can tell you the time and date, greet you, and open common websites. Connect an AI API in Settings for broader conversations.';
    }
    if (q.startsWith('open ')) {
      final target = q.substring(5).trim();
      final sites = <String, String>{
        'google': 'https://www.google.com',
        'youtube': 'https://www.youtube.com',
        'wikipedia': 'https://www.wikipedia.org',
        'gmail': 'https://mail.google.com',
        'maps': 'https://maps.google.com',
      };
      final url = sites[target] ?? (target.contains('.') ? 'https://$target' : null);
      if (url != null) {
        final uri = Uri.tryParse(url);
        if (uri != null && await canLaunchUrl(uri)) {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
          return 'Opening $target.';
        }
        return 'I could not open that website. Please check your browser.';
      }
      return 'I do not know that app or website yet. Try Google, YouTube, Gmail, Maps, or a domain such as example.com.';
    }
    if (q.contains('offline')) {
      return 'Offline mode is available for built-in commands. General AI answers require an internet connection and a configured AI endpoint.';
    }
    return null;
  }

  Future<String> _askOnline(String prompt) async {
    if (_apiKey.trim().isEmpty) {
      return 'Online AI is not configured yet. Open Settings and add your AI provider endpoint, model, and API key. You can still use offline commands.';
    }
    final uri = Uri.tryParse(_endpoint.trim());
    if (uri == null || !uri.hasScheme) {
      return 'The API endpoint URL in Settings is not valid.';
    }

    final response = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${_apiKey.trim()}',
          },
          body: jsonEncode({
            'model': _model,
            'messages': [
              {
                'role': 'system',
                'content':
                    'You are JARVIS, a helpful, concise personal assistant. Be clear and friendly. Do not claim to perform actions you cannot perform.'
              },
              {'role': 'user', 'content': prompt},
            ],
            'temperature': 0.7,
          }),
        )
        .timeout(const Duration(seconds: 45));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      return 'The AI service returned HTTP ${response.statusCode}. Check your endpoint, model, API key, and provider quota.';
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final choices = data['choices'] as List<dynamic>?;
    if (choices == null || choices.isEmpty) {
      return 'The AI service returned an unexpected response.';
    }
    final message = choices.first['message'] as Map<String, dynamic>?;
    return (message?['content'] ?? 'I did not receive a text answer.').toString();
  }

  Future<void> _send([String? override]) async {
    final text = (override ?? _input.text).trim();
    if (text.isEmpty || _busy) return;
    _input.clear();
    _addMessage(text, true);
    setState(() => _busy = true);

    String answer;
    try {
      final local = await _offlineCommand(text);
      if (local != null) {
        answer = local;
      } else if (_onlineMode) {
        answer = await _askOnline(text);
      } else {
        answer = 'I am in offline mode. Try asking for the time, date, or say "open YouTube".';
      }
    } catch (e) {
      answer = 'I could not reach the AI service. Check your internet connection and settings. Details: $e';
    }

    if (!mounted) return;
    _addMessage(answer, false);
    await _say(answer);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _showSettings() async {
    final endpoint = TextEditingController(text: _endpoint);
    final model = TextEditingController(text: _model);
    final key = TextEditingController(text: _apiKey);
    bool online = _onlineMode;
    bool speak = _speakReplies;
    double pitch = _voicePitch;
    double rate = _voiceRate;
    String voiceName = _voiceName;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF101D31),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 20, right: 20, top: 22,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('JARVIS SETTINGS',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
                const SizedBox(height: 14),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Use online AI when available'),
                  value: online,
                  onChanged: (v) => setSheet(() => online = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Speak responses aloud'),
                  value: speak,
                  onChanged: (v) => setSheet(() => speak = v),
                ),
                const SizedBox(height: 8),
                const Text('VOICE SETTINGS', style: TextStyle(
                  color: Color(0xFF72DFFF), fontWeight: FontWeight.bold, letterSpacing: 1.2)),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  value: _availableVoices.any((v) => v['name'] == voiceName) ? voiceName : '',
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Installed English voice',
                    helperText: 'Choose a lower-sounding voice if your phone provides one.',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('System default voice')),
                    ..._availableVoices.map((v) => DropdownMenuItem(
                      value: v['name']!, child: Text('${v['name']} (${v['locale']})',
                        overflow: TextOverflow.ellipsis))),
                  ],
                  onChanged: (v) => setSheet(() => voiceName = v ?? ''),
                ),
                const SizedBox(height: 8),
                Text('Voice pitch: ${pitch.toStringAsFixed(2)}'),
                Slider(
                  value: pitch, min: 0.5, max: 1.2, divisions: 14,
                  label: pitch.toStringAsFixed(2),
                  onChanged: (v) => setSheet(() => pitch = v),
                ),
                Text('Speaking speed: ${rate.toStringAsFixed(2)}'),
                Slider(
                  value: rate, min: 0.30, max: 0.60, divisions: 15,
                  label: rate.toStringAsFixed(2),
                  onChanged: (v) => setSheet(() => rate = v),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await _tts.setLanguage('en-US');
                    await _tts.setSpeechRate(rate);
                    await _tts.setPitch(pitch);
                    if (voiceName.isNotEmpty) {
                      final matches = _availableVoices.where((v) => v['name'] == voiceName);
                      if (matches.isNotEmpty) {
                        final v = matches.first;
                        await _tts.setVoice({'name': v['name']!, 'locale': v['locale']!});
                      }
                    }
                    await _tts.speak('Hello. I am JARVIS. Voice system test successful.');
                  },
                  icon: const Icon(Icons.volume_up),
                  label: const Text('TEST VOICE'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: endpoint,
                  decoration: const InputDecoration(
                    labelText: 'OpenAI-compatible chat completions URL',
                    hintText: 'https://.../v1/chat/completions',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: model,
                  decoration: const InputDecoration(
                    labelText: 'Model name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: key,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'API key',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Your API key is stored in this app’s local preferences. Do not share your APK with your key inside it.',
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    setState(() {
                      _endpoint = endpoint.text.trim();
                      _model = model.text.trim();
                      _apiKey = key.text;
                      _onlineMode = online;
                      _speakReplies = speak;
                      _voicePitch = pitch;
                      _voiceRate = rate;
                      _voiceName = voiceName;
                    });
                    await _saveSettings();
                    await _applyVoice();
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const SizedBox(
                    width: double.infinity,
                    child: Center(child: Text('SAVE SETTINGS')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    endpoint.dispose();
    model.dispose();
    key.dispose();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _speech.stop();
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF081426),
        title: const Row(
          children: [
            Icon(Icons.blur_circular, color: Color(0xFF20C8FF)),
            SizedBox(width: 10),
            Text('J.A.R.V.I.S.', style: TextStyle(letterSpacing: 2, fontWeight: FontWeight.bold)),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: _showSettings,
            icon: const Icon(Icons.settings_outlined, color: Color(0xFF72DFFF)),
            label: const Text('SETTINGS', style: TextStyle(
              color: Color(0xFF72DFFF), fontWeight: FontWeight.bold, letterSpacing: 1)),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 18),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF0B2743), Color(0xFF07101F)],
              ),
            ),
            child: Column(
              children: [
                Icon(
                  _listening ? Icons.graphic_eq : Icons.hub,
                  size: 54,
                  color: const Color(0xFF20C8FF),
                ),
                const SizedBox(height: 8),
                Text(
                  _listening ? 'LISTENING...' : (_busy ? 'THINKING...' : 'SYSTEM ONLINE'),
                  style: const TextStyle(
                    color: Color(0xFF72DFFF),
                    letterSpacing: 3,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _onlineMode ? 'Online AI + offline commands' : 'Offline commands only',
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.all(14),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final m = _messages[index];
                return Align(
                  alignment: m.fromUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 310),
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: m.fromUser ? const Color(0xFF124B70) : const Color(0xFF142238),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: m.fromUser ? const Color(0xFF20C8FF) : Colors.white12,
                      ),
                    ),
                    child: Text(m.text, style: const TextStyle(fontSize: 15, height: 1.35)),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  IconButton.filledTonal(
                    onPressed: _startListening,
                    icon: Icon(_listening ? Icons.stop : Icons.mic),
                    tooltip: 'Voice input',
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      onSubmitted: (_) => _send(),
                      textInputAction: TextInputAction.send,
                      decoration: InputDecoration(
                        hintText: 'Ask JARVIS anything...',
                        filled: true,
                        fillColor: const Color(0xFF101D31),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _busy ? null : () => _send(),
                    icon: const Icon(Icons.arrow_upward),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
