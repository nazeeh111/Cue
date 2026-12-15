# Compatibility checks

Run these on an Apple silicon Mac with Xcode 26 or later. Keep all recordings and transcripts local. Only synthetic voices belong in this procedure.

## Fast path

Run `swift test -j 2` and `swift run cue-check`. Check the exact corrected quote at L3, the prior version, the microphone time and the final conflict. Run `swift run cue-check --soak 90` for a time-compressed 90-minute transcript with one scripted cycle per minute. This measures decision time after text is final. It excludes speech recognition, networking, rendering and user reading time.

## Synthetic audio

These optional tools require Python 3.10+, network for initial public downloads and disk space for models. The download script checks pinned SHA-256s. It installs nothing globally. Inspect [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) and its model cards before use. No model, generated recording or third-party binary is included in Cue.

```sh
./scripts/speech-assets.sh
python3 scripts/voices.py
python3 scripts/listen.py
swift run cue-check --decoded .work/speech/batch-synthetic.json
swift run cue-check --decoded .work/speech/batch-noise.json
swift run cue-check --decoded .work/speech/streaming-synthetic.json
swift run cue-check --native .work/speech
```

The fixture has separate microphone and remote channels. The two speakers overlap three times. The recognizers use known segment boundaries. The reference text is held back from the recognizers. Zipformer receives 80 ms frames. Whisper gets complete utterances. Both receive silence padding. Recognition runs as fast as the host permits. The native check requires the Apple en-US asset. A missing correction or personal attribution fails the decoded check. Inspect the dispute and spoken-correction fields separately.

## Interactive checks

On a logged-in Mac, launch Cue from Finder. Run Rehearse, focus another app and verify no keystrokes move to Cue. Compare panel bounds before and after the correction. Click the source count. Hide during a correction, restore, dismiss, pause and clear. Confirm no new answer appears while hidden. Use `swift run Cue --self-check` for the automated synthetic window check.

Test mic alone, system audio alone and both with synthetic voices, with and without headphones. Verify interruption timestamps. Change the default device and confirm a stop or a clear recovery indication. Deny each permission in a separate test account. Test a stale document, a deleted note and a GitHub outage. Verify secrets do not appear in evidence.

For each application and OS version, share a single synthetic slide window labelled “Orchard quarterly”. Keep Cue visible over it showing the rehearsal correction. Inspect a separate receiver and the exported recording. Check that the slide is visible, Cue text is absent and a positive control can actually detect the overlay. Repeat after switching displays and moving the panel. Treat any absent measurement as unverified. For entire-display sharing, hide all Cue windows first. Never use an actual meeting to test this.

## Failures and contributions

Report problems through [GitHub issues](https://github.com/nazeeh111/Cue/issues). Include only OS version, build, mode and synthetic reproduction steps. Do not post credentials, private names, real calls, notes, crash reports with paths or private screenshots.
