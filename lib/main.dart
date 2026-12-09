

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

void main() {
  runApp(const JarvisApp());
}

class JarvisApp extends StatelessWidget {
  const JarvisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: const JarvisHome(),
    );
  }
}

class JarvisHome extends StatefulWidget {
  const JarvisHome({super.key});

  @override
  State<JarvisHome> createState() => _JarvisHomeState();
}

class _JarvisHomeState extends State<JarvisHome> {
  final stt.SpeechToText speech = stt.SpeechToText();
  final FlutterTts tts = FlutterTts();

  bool listening = false;
  String status = 'SYSTEM ONLINE';
  String response = 'Hello! I am JARVIS. How may I help you?';

  @override
  void initState() {
    super.initState();
    setupVoice();
  }

  Future<void> setupVoice() async {
    await tts.setLanguage('en-US');
    await tts.setPitch(0.72);
    await tts.setSpeechRate(0.40);
    await tts.setVolume(1.0);

    try {
      final voices = await tts.getVoices;
      if (voices is List) {
        for (final voice in voices) {
          if (voice is Map) {
            final locale =
                (voice['locale'] ?? '').toString().toLowerCase();
            final name =
                (voice['name'] ?? '').toString().toLowerCase();

            if ((locale == 'en-us' ||
                    locale.startsWith('en-us-')) &&
                (name.contains('male') || name.contains('man'))) {
              await tts.setVoice({
                'name': voice['name'],
                'locale': voice['locale'],
              });
              break;
            }
          }
        }
      }
    } catch (_) {
      // Use the phone's default English voice.
    }
  }

  Future<void> speak(String text) async {
    await tts.stop();
    await tts.speak(text);
  }

  Future<void> startListening() async {
    bool available = await speech.initialize();

    if (!available) {
      setState(() {
        status = 'MICROPHONE UNAVAILABLE';
      });
      return;
    }

    setState(() {
      listening = true;
      status = 'LISTENING...';
    });

    await speech.listen(
      onResult: (result) {
        if (result.finalResult) {
          processCommand(result.recognizedWords);
        }
      },
    );
  }

  Future<void> stopListening() async {
    await speech.stop();
    setState(() {
      listening = false;
      status = 'SYSTEM ONLINE';
    });
  }

  Future<void> processCommand(String command) async {
    final input = command.toLowerCase();
    String answer;

    if (input.contains('hello') || input.contains('hi jarvis')) {
      answer = 'Hello! It is good to hear from you.';
    } else if (input.contains('time')) {
      answer = 'The time is ${TimeOfDay.now().format(context)}.';
    } else if (input.contains('date')) {
      final now = DateTime.now();
      answer = 'Today is ${now.day}/${now.month}/${now.year}.';
    } else if (input.contains('your name')) {
      answer = 'I am JARVIS, your personal assistant.';
    } else if (input.contains('who are you')) {
      answer = 'I am JARVIS, created to assist you.';
    } else {
      answer =
          'I heard you say $command. My AI connection is not configured yet.';
    }

    setState(() {
      response = answer;
      status = 'SYSTEM ONLINE';
      listening = false;
    });

    await speak(answer);
  }

  @override
  void dispose() {
    speech.stop();
    tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF050B16),
      appBar: AppBar(
        backgroundColor: const Color(0xFF07172B),
        title: const Text(
          'J.A.R.V.I.S',
          style: TextStyle(
            color: Colors.cyanAccent,
            letterSpacing: 4,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.memory,
                size: 100,
                color: Colors.cyanAccent,
              ),
              const SizedBox(height: 20),
              Text(
                status,
                style: const TextStyle(
                  color: Colors.cyanAccent,
                  letterSpacing: 3,
                ),
              ),
              const SizedBox(height: 35),
              Text(
                response,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 19,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 45),
              GestureDetector(
                onTap: listening ? stopListening : startListening,
                child: Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: listening
                        ? Colors.redAccent
                        : Colors.blueAccent,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.cyanAccent.withOpacity(0.4),
                        blurRadius: 25,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                  child: Icon(
                    listening ? Icons.mic : Icons.mic_none,
                    size: 55,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'TAP TO SPEAK',
                style: TextStyle(
                  color: Colors.cyanAccent,
                  letterSpacing: 2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
