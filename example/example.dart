import 'package:flutter/material.dart';
import 'package:templum_music/templum_music.dart';
import 'package:templum_music_midi/templum_music_midi.dart';

void main() => runApp(const MaterialApp(home: PlaybackExample()));

/// Plays a short phrase with chords, highlighting the notes as they sound.
class PlaybackExample extends StatefulWidget {
  const PlaybackExample({super.key});

  @override
  State<PlaybackExample> createState() => _PlaybackExampleState();
}

class _PlaybackExampleState extends State<PlaybackExample> {
  final _output = SoloudNoteOutput();
  late final _player = ScorePlayer(
    output: _output,
    tempo: 100,
    strum: const Duration(milliseconds: 25),
  );

  final _measures = [
    Measure(
      number: 1,
      notes: [
        for (final (i, name) in ['C4', 'E4', 'G4', 'B4'].indexed)
          Note(
            pitch: Pitch.parse(name),
            duration: NoteDuration.quarter,
            startBeat: i.toDouble(),
          ),
      ],
    ),
    const Measure(
      number: 2,
      notes: [
        Note.chord(
          pitches: [Pitch.c4, Pitch.e4, Pitch.g4, Pitch.b4],
          duration: NoteDuration.whole,
          startBeat: 0,
        ),
      ],
    ),
  ];

  @override
  void initState() {
    super.initState();
    _player
      ..setMeasures(_measures)
      ..addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _player.dispose();
    _output.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('templum_music_midi')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: SheetMusicView(
          measures: _measures,
          playbackBeat: _player.playhead,
          onNoteTap: (note, _) => _player.preview(note),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _player.toggle,
        child: Icon(_player.isPlaying ? Icons.pause : Icons.play_arrow),
      ),
    );
  }
}
