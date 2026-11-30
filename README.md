# templum_music_midi

Polyphonic note playback for [`templum_music`](https://pub.dev/packages/templum_music) on **Android, iOS,
macOS, Windows, Linux and Web**, built on
[`flutter_soloud`](https://pub.dev/packages/flutter_soloud).

## Install

```yaml
dependencies:
  templum_music: ^0.3.0
  templum_music_midi: ^0.1.0
```

To develop next to a local `templum_music_lib` checkout, add a
`pubspec_overrides.yaml` (git-ignored):

```yaml
dependency_overrides:
  templum_music:
    path: ../templum_music_lib
```

## Usage

```dart
import 'package:templum_music/templum_music.dart';
import 'package:templum_music_midi/templum_music_midi.dart';

final output = SoloudNoteOutput();               // synthesized tone, no assets
final player = ScorePlayer(output: output)..setMeasures(measures);

SheetMusicView(
  measures: measures,
  playbackBeat: player.playhead,                 // highlight while playing
  onNoteTap: (note, _) => player.preview(note),  // tap to hear
);

await player.play();
```

Several outputs (e.g. one per screen) can coexist: the underlying SoLoud
engine is shared and only shut down when the last output is disposed.

See [`example/example.dart`](example/example.dart) for a complete app.

* `SoloudNoteOutput()` — piano-like additive synth (`ToneSynth`), rendered per
  key on demand and cached. `ScorePlayer.setMeasures` pre-renders the keys a
  score uses.
* `SoloudNoteOutput.sampled(samples: [InstrumentSample(rootMidi: 60, bytes: wav)])`
  — your own recordings, re-pitched from the nearest sample.

Platform notes: macOS needs a deployment target ≥ 10.15, Android minSdk ≥ 21,
iOS ≥ 13. For Web, follow the flutter_soloud
[web setup](https://docs.page/alnitak/flutter_soloud_docs/get_started/setup).

## License

Apache License 2.0 — see [LICENSE](LICENSE). Copyright (c) 2026 Leonardo Pinho.
