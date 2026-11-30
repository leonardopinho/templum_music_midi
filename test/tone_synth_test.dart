import 'package:flutter_test/flutter_test.dart';
import 'package:templum_music_midi/templum_music_midi.dart';

void main() {
  test('ToneSynth renders a valid WAV for middle C', () {
    const synth = ToneSynth(length: Duration(milliseconds: 500));
    final wav = synth.renderWav(60);
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(wav.length, 44 + 22050 * 2);
  });

  test('ToneSynth output is not silent and stays within 16-bit range', () {
    const synth = ToneSynth(length: Duration(milliseconds: 300));
    final pcm = synth.renderPcm(69);
    final peak = pcm.map((s) => s.abs()).reduce((a, b) => a > b ? a : b);
    expect(peak, greaterThan(20000));
    expect(peak, lessThanOrEqualTo(32767));
  });
}
