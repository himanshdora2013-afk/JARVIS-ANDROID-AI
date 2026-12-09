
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
      title: 'JARVIS AI',
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF050B14),
        colorScheme: const ColorScheme.dark(
          primary: Colors.cyanAccent,
        ),
      ),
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
    await tts.setPitch(0.75);
    await tts.setSpeechRate(0.42);
    await tts.setVolume(1.0);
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

  Future<void> processCommand(String command) async {
    String input = command.toLowerCase();
    String answer;

    if (input.contains('hello') || input.contains('hi jarvis')) {
      answer = 'Hello! It is good to hear from you.';
    } else if (input.contains('time')) {
      answer = 'The time is ${TimeOfDay.now().format(context)}.';
    } else if (input.contains('date')) {
      answer = 'Today is ${DateTime.now().day}/${DateTime.now().month}/${DateTime.now().year}.';
    } else if (input.contains('your name')) {
      answer = 'I am JARVIS, your personal AI assistant.';
    } else if (input.contains('who are you')) {
      answer = 'I am JARVIS, created to assist you.';
    } else {
      answer = 'I heard you say $command. My advanced AI connection is not configured yet.';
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
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'J.A.R.V.I.S',
                style: TextStyle(
                  fontSize: 34,
                  letterSpacing: 8,
                  color: Colors.cyanAccent,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'PERSONAL AI ASSISTANT',
                style: TextStyle(
                  color: Colors.white54,
                  letterSpacing: 3,
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 55),
              Container(
                height: 190,
                width: 190,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.cyanAccent,
                    width: 3,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.cyanAccent.withOpacity(0.3),
                      blurRadius: 35,
                      spreadRadius: 8,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.memory,
                  size: 100,
                  color: Colors.cyanAccent,
                ),
              ),
              const SizedBox(height: 35),
              Text(
                status,
                style: const TextStyle(
                  color: Colors.cyanAccent,
                  letterSpacing: 3,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                response,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 45),
              GestureDetector(
                onTap: listening
                    ? () async {
                        await speech.stop();
                        setState(() {
                          listening = false;
                          status = 'SYSTEM ONLINE';
                        });
                      }
                    : startListening,
                child: Container(
                  height: 85,
                  width: 85,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.cyanAccent.withOpacity(0.12),
                    border: Border.all(
                      color: Colors.cyanAccent,
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    listening ? Icons.stop : Icons.mic,
                    color: Colors.cyanAccent,
                    size: 38,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'TAP TO SPEAK',
                style: TextStyle(
                  color: Colors.white54,
                  letterSpacing: 2,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
