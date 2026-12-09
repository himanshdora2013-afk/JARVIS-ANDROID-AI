
Future<void> setupVoice() async {
  await tts.setLanguage('en-US');
  await tts.setPitch(0.72);
  await tts.setSpeechRate(0.40);
  await tts.setVolume(1.0);

  try {
    final voices = await tts.getVoices;

    if (voices is List) {
      final englishVoices = voices.where((voice) {
        if (voice is! Map) return false;
        final locale =
            (voice['locale'] ?? '').toString().toLowerCase();
        return locale == 'en-us' ||
            locale.startsWith('en-us-');
      }).toList();

      for (final voice in englishVoices) {
        if (voice is Map) {
          final name =
              (voice['name'] ?? '').toString().toLowerCase();

          if (name.contains('male') || name.contains('man')) {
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
    // Keep the lower-pitched fallback voice.
  }
}

      
