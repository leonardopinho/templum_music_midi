## 0.1.0

* First release.
* `SoloudNoteOutput`: polyphonic `NoteOutput` for `templum_music`'s
  `ScorePlayer` on every Flutter platform, via `flutter_soloud`. The SoLoud
  engine is shared (reference-counted) between outputs.
* `ToneSynth`: asset-free, piano-like additive synth rendered to WAV.
* Sampled-instrument mode (`SoloudNoteOutput.sampled`) re-pitching your own
  recordings.
