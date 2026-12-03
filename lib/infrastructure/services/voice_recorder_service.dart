import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

// servicio para grabar notas de voz temporales .m4a y borrarlas al terminar
class VoiceRecorderService {
  final AudioRecorder _audioRecorder = AudioRecorder();

  // pide permiso de microfono , inicia grabacion en temporal
  Future<bool> startRecording() async {
    final bool hasPermission = await _audioRecorder.hasPermission();
    if (!hasPermission) {
      return false;
    }

    final Directory tempDir = await getTemporaryDirectory();
    final String filePath =
        '${tempDir.path}/voice_note_${DateTime.now().millisecondsSinceEpoch}.m4a';

    await _audioRecorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 128000,
        sampleRate: 44100,
        numChannels: 1,
      ),
      path: filePath,
    );

    return true;
  }

  // para la grabacion activa y retorna la ruta
  Future<String?> stopRecording() async {
    if (await _audioRecorder.isRecording()) {
      return _audioRecorder.stop();
    }
    return null;
  }

  // ya que el el backend confirma el envio, se slimina el temporal
  Future<void> purgeTemporaryAudio(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final File file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      //  no hace nada si ya se limpio
    }
  }

  // libera recursos del recorder
  Future<void> dispose() async {
    await _audioRecorder.dispose();
  }
}
