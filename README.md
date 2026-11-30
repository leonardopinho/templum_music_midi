# templum_music_midi

Polyphonic note playback for [`templum_music`](https://github.com/leonardopinho/tenplum_music) on **Android, iOS,
macOS, Windows, Linux and Web**, built on
[`flutter_soloud`](https://pub.dev/packages/flutter_soloud).

## Install

```yaml
dependencies:
  templum_music:
    git: https://github.com/leonardopinho/tenplum_music.git
  templum_music_midi:
    git: https://github.com/leonardopinho/templum_music_midi.git
```

For local development next to a `templum_music_lib` checkout, create a
`pubspec_overrides.yaml` (git-ignored):

```yaml
dependency_overrides:
  templum_music:
    path: ../templum_music_lib
```

## Usage

```dart
final output = SoloudNoteOutput();               // synthesized tone, no assets
final player = ScorePlayer(output: output)..setMeasures(measures);
await player.play();
```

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
