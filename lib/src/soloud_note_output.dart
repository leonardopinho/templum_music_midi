import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:templum_music/templum_music.dart';

import 'tone_synth.dart';

/// Recorded sound for one MIDI key, used by [SoloudNoteOutput.sampled].
class InstrumentSample {
  /// Key at which [bytes] sounds at its original pitch.
  final int rootMidi;

  /// Audio file contents (WAV, MP3, OGG or FLAC).
  final Uint8List bytes;

  const InstrumentSample({required this.rootMidi, required this.bytes});
}

/// Cross-platform polyphonic [NoteOutput] built on `flutter_soloud`
/// (Android, iOS, macOS, Windows, Linux and Web).
///
/// By default every key is synthesized on demand by [ToneSynth], so no audio
/// assets are needed. With [SoloudNoteOutput.sampled] you provide one or more
/// recorded notes and the nearest one is re-pitched for each key.
class SoloudNoteOutput extends NoteOutput {
  SoloudNoteOutput({
    this.synth = const ToneSynth(),
    this.volume = 0.7,
    this.release = const Duration(milliseconds: 140),
  }) : samples = const [];

  SoloudNoteOutput.sampled({
    required this.samples,
    this.volume = 0.7,
    this.release = const Duration(milliseconds: 140),
  }) : synth = const ToneSynth(),
       assert(samples.isNotEmpty);

  final ToneSynth synth;
  final List<InstrumentSample> samples;

  /// Master volume (0..1), scaled by note velocity.
  double volume;

  /// Fade-out time when a key is released.
  final Duration release;

  final SoLoud _soloud = SoLoud.instance;

  // SoLoud is a process-wide singleton shared by every output (e.g. one per
  // screen). Reference-count it so disposing one output never shuts the
  // engine down under another.
  static int _engineUsers = 0;
  static bool _engineStartedByUs = false;
  bool _registered = false;
  final Map<int, AudioSource> _sources = {};
  final Map<int, Future<AudioSource>> _loading = {};
  final Map<int, List<SoundHandle>> _voices = {};
  final Set<int> _held = {};
  Future<void>? _init;
  bool _disposed = false;

  @override
  Future<void> init() => _init ??= _doInit();

  Future<void> _doInit() async {
    if (!_registered) {
      _registered = true;
      _engineUsers++;
    }
    if (!_soloud.isInitialized) {
      await _soloud.init();
      _engineStartedByUs = true;
    }
  }

  /// Re-initializes if the engine was shut down elsewhere (sources loaded
  /// into a previous engine instance are no longer valid).
  Future<void> _ensureEngine() async {
    if (_soloud.isInitialized) return init();
    _sources.clear();
    _loading.clear();
    _voices.clear();
    _init = null;
    await init();
  }

  /// Renders/loads every key in [midiNotes] ahead of time.
  @override
  Future<void> prepare(Iterable<int> midiNotes) async {
    await _ensureEngine();
    for (final m in midiNotes.toSet()) {
      await _sourceFor(_sourceKey(m));
    }
  }

  @override
  void noteOn(int midi, {int velocity = 90}) {
    if (_disposed) return;
    if (!_soloud.isInitialized) {
      _held.add(midi);
      _ensureEngine().then((_) {
        if (_held.contains(midi) && !_disposed) noteOn(midi, velocity: velocity);
      });
      return;
    }
    _held.add(midi);
    final key = _sourceKey(midi);
    final source = _sources[key];
    if (source != null) {
      _start(midi, source, velocity);
    } else {
      // Not rendered yet: start as soon as it is, unless already released.
      _sourceFor(key).then((s) {
        if (_held.contains(midi) && !_disposed) _start(midi, s, velocity);
      });
    }
  }

  @override
  void noteOff(int midi) {
    _held.remove(midi);
    final handles = _voices.remove(midi);
    if (handles == null || !_soloud.isInitialized) return;
    for (final h in handles) {
      _soloud.fadeVolume(h, 0, release);
      _soloud.scheduleStop(h, release + const Duration(milliseconds: 20));
    }
  }

  @override
  void allNotesOff() {
    for (final midi in _voices.keys.toList()) {
      noteOff(midi);
    }
    _held.clear();
  }

  /// Releases this output's sounds. The shared audio engine is shut down
  /// only when the last output that uses it is disposed, and only if one of
  /// them started it.
  @override
  Future<void> dispose() async {
    if (_disposed) return;
    allNotesOff();
    _disposed = true;
    if (_registered) {
      _registered = false;
      _engineUsers--;
    }
    if (!_soloud.isInitialized) return;
    for (final s in _sources.values) {
      await _soloud.disposeSource(s);
    }
    _sources.clear();
    if (_engineUsers <= 0 && _engineStartedByUs) {
      _engineUsers = 0;
      _engineStartedByUs = false;
      _soloud.deinit();
    }
  }

  // ---------------------------------------------------------------------------

  void _start(int midi, AudioSource source, int velocity) {
    final v = (velocity.clamp(1, 127) / 127.0);
    final handle = _soloud.play(source, volume: volume * v);
    if (samples.isNotEmpty) {
      final root = _nearestSample(midi).rootMidi;
      _soloud.setRelativePlaySpeed(
        handle,
        math.pow(2, (midi - root) / 12.0).toDouble(),
      );
    }
    _voices.putIfAbsent(midi, () => []).add(handle);
  }

  /// Synth mode: one source per key. Sampled mode: one source per sample.
  int _sourceKey(int midi) =>
      samples.isEmpty ? midi : _nearestSample(midi).rootMidi;

  InstrumentSample _nearestSample(int midi) => samples.reduce(
    (a, b) => (a.rootMidi - midi).abs() <= (b.rootMidi - midi).abs() ? a : b,
  );

  Future<AudioSource> _sourceFor(int key) {
    final ready = _sources[key];
    if (ready != null) return Future.value(ready);
    return _loading.putIfAbsent(key, () async {
      await _ensureEngine();
      final bytes = samples.isEmpty
          ? synth.renderWav(key)
          : samples.firstWhere((s) => s.rootMidi == key).bytes;
      final source = await _soloud.loadMem('templum_key_$key.wav', bytes);
      _sources[key] = source;
      unawaited(_loading.remove(key));
      return source;
    });
  }
}
