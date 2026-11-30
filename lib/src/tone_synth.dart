import 'dart:math' as math;
import 'dart:typed_data';

/// Renders a short, piano-like tone for a MIDI key as an in-memory WAV file.
///
/// Additive synthesis (a few decaying, slightly inharmonic partials) — no
/// sample files, no licensing concerns, identical on every platform. Low notes
/// ring longer and darker; high notes are shorter and brighter.
class ToneSynth {
  const ToneSynth({
    this.sampleRate = 44100,
    this.length = const Duration(milliseconds: 2600),
    this.partials = const [1.0, 0.45, 0.25, 0.13, 0.08, 0.05, 0.03],
    this.inharmonicity = 0.0003,
    this.attack = const Duration(milliseconds: 4),
  });

  final int sampleRate;

  /// Total rendered length; the note fades out naturally before the end.
  final Duration length;

  /// Relative amplitude of each harmonic (1st = fundamental).
  final List<double> partials;

  /// Stretch of upper partials, as in real piano strings.
  final double inharmonicity;

  final Duration attack;

  /// 16-bit mono PCM samples for [midi].
  Int16List renderPcm(int midi) {
    final f0 = 440.0 * math.pow(2, (midi - 69) / 12.0);
    final n = (sampleRate * length.inMicroseconds / 1e6).round();
    final attackN = math.max(1, (sampleRate * attack.inMicroseconds / 1e6).round());
    final tailN = math.min(n, (sampleRate * 0.06).round());

    // Lower notes sustain longer.
    final baseDecay = (1.8 * math.pow(2, -(midi - 60) / 24.0)).clamp(0.35, 3.0);
    final nyquist = sampleRate / 2.0;

    final freqs = <double>[];
    final amps = <double>[];
    final decays = <double>[];
    for (var k = 1; k <= partials.length; k++) {
      final fk = f0 * k * math.sqrt(1 + inharmonicity * k * k);
      if (fk >= nyquist * 0.9) break;
      freqs.add(2 * math.pi * fk / sampleRate);
      // Upper partials get quieter for high notes (darker timbre down low is
      // natural already) and decay faster.
      final brightness = midi > 84 ? 0.6 : 1.0;
      amps.add(partials[k - 1] * (k == 1 ? 1.0 : brightness));
      decays.add(baseDecay / (1 + 0.7 * (k - 1)));
    }
    final norm = amps.fold(0.0, (a, b) => a + b);

    final out = Float64List(n);
    var peak = 1e-9;
    for (var i = 0; i < n; i++) {
      final t = i / sampleRate;
      var s = 0.0;
      for (var k = 0; k < freqs.length; k++) {
        s += amps[k] * math.exp(-t / decays[k]) * math.sin(freqs[k] * i);
      }
      s /= norm;
      if (i < attackN) s *= i / attackN;
      if (i >= n - tailN) s *= (n - i) / tailN;
      out[i] = s;
      if (s.abs() > peak) peak = s.abs();
    }

    final pcm = Int16List(n);
    final gain = 0.85 / peak * 32767;
    for (var i = 0; i < n; i++) {
      pcm[i] = (out[i] * gain).round().clamp(-32768, 32767);
    }
    return pcm;
  }

  /// A complete WAV file (RIFF, PCM 16-bit mono) for [midi].
  Uint8List renderWav(int midi) => encodeWav(renderPcm(midi), sampleRate);
}

/// Wraps 16-bit mono [pcm] samples in a WAV container.
Uint8List encodeWav(Int16List pcm, int sampleRate) {
  final dataBytes = pcm.length * 2;
  final bytes = ByteData(44 + dataBytes);
  void ascii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      bytes.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  bytes.setUint32(4, 36 + dataBytes, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little); // fmt chunk size
  bytes.setUint16(20, 1, Endian.little); // PCM
  bytes.setUint16(22, 1, Endian.little); // mono
  bytes.setUint32(24, sampleRate, Endian.little);
  bytes.setUint32(28, sampleRate * 2, Endian.little); // byte rate
  bytes.setUint16(32, 2, Endian.little); // block align
  bytes.setUint16(34, 16, Endian.little); // bits per sample
  ascii(36, 'data');
  bytes.setUint32(40, dataBytes, Endian.little);
  for (var i = 0; i < pcm.length; i++) {
    bytes.setInt16(44 + i * 2, pcm[i], Endian.little);
  }
  return bytes.buffer.asUint8List();
}
