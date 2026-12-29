import 'package:speech_to_text/speech_to_text.dart' as stt;

/// Shared speech-to-text wrapper for voice input across the app.
///
/// A single SpeechToText instance is reused by Create Request and Chatroom.
class SpeechRecognitionService {
  SpeechRecognitionService._();

  static final SpeechRecognitionService instance = SpeechRecognitionService._();

  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _initialized = false;

  void Function(String status)? _onStatus;
  void Function(String message)? _onError;

  Future<bool> startListening({
    required void Function(String recognizedText, bool isFinal) onResult,
    required void Function(String status) onStatus,
    required void Function(String message) onError,
  }) async {
    // Refresh callbacks for the screen that is currently using the service.
    _onStatus = onStatus;
    _onError = onError;

    if (!_initialized) {
      _initialized = await _speech.initialize(
        onStatus: (status) => _onStatus?.call(status),
        onError: (error) => _onError?.call(error.errorMsg),
      );
    }

    if (!_initialized) return false;

    await _speech.listen(
      onResult: (result) {
        onResult(result.recognizedWords, result.finalResult);
      },
      listenOptions: stt.SpeechListenOptions(
        listenFor: const Duration(minutes: 1),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        cancelOnError: false,
      ),
    );

    return true;
  }

  Future<void> stopListening() async {
    if (_speech.isListening) {
      await _speech.stop();
    }
  }

  bool get isListening => _speech.isListening;
}
