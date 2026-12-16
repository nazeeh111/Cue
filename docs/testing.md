# Reproduce Cue’s compatibility checks

Everything in this procedure uses synthetic speech, invented projects or public test revisions. Use a Mac with Apple silicon and macOS 26 or later. The [measurement report](measurements.md) distinguishes completed checks from follow-up trials.

## From Finder

1. Extract the [release ZIP](https://github.com/nazeeh111/Cue/releases/download/v0.2.0/Cue-0.2.0-arm64.zip). Open the app and confirm **Capture off**. There should be no microphone, screen or provider request on a fresh launch.
2. Choose **Try a live correction**. In **Answer**, check the speaker’s index and the team’s Friday release. **Revision** should keep the index, replace Friday with a Monday plan and show both versions of line 3. **Conflict** should ask a question. Use the three step buttons to go back and compare.
3. Choose **Float answer**, switch to a text editor and keep typing. Open the book to inspect proof, expand and collapse with ⌃⌥⌘R, hold with the pin, hide, show, dismiss and pause. The floating answer and its proof window must not take the editor’s input focus. Open Cue again from its menu bar.
4. Choose **My profile → Try a fictional example**. Preview the introduction and the Garden alias. Try **My work → Review wording**. Test a private topic and switch between short and long answers. See the [profile guide](personalization.md).
5. In **Meeting → Start meeting**, change the selected inputs. Check that the consent control resets. Cancel without starting. **Audio & timing** also lets you review the configuration without starting.
6. Run the [sharing checks](#screen-sharing). You can use all of these tests without an external account.

## Clean developer run

Use Xcode 26+, Swift 6.2+ and Python 3.10+. The main app uses Apple frameworks with no third-party Swift dependencies.

```sh
git clone https://github.com/nazeeh111/Cue.git
cd Cue
git rev-parse HEAD
swift test -j 2
swift build --product cue-check -j 2
.build/debug/cue-check --demo
.build/debug/cue-check --github 0be9081d39e200cad96ff3de3276d76673e0c525 9aa0556322fcfe1cd8f9b8d0e12863445ed3a522
.build/debug/cue-check --soak 90
.build/debug/cue-check --turns
.build/debug/cue-check --personal
python3 scripts/check-cycles.py
./scripts/package.sh
python3 scripts/check-package.py .artifacts/latest/Cue-0.2.0-arm64.zip
git status --short
```

For a release comparison, check out its tag before building. The GitHub check reads the two public revisions over the network, using the dates on the revisions as the replay clock. A quota response is a failed refresh. The GitHub Actions version can use the runner’s short-lived read-only token. The ordinary public test requires no credential.

The package check reopens the ZIP, validates the digest, file list, executable, usage strings, icon and version, then verifies the extracted signature in a fresh temporary folder. A successful local signature check cannot establish notarization. macOS file providers may add metadata to an expanded app in a synced folder.

Maintainers can stage a package from the **macOS compatibility** workflow on the main branch. Create an empty v0.2.0 release draft targeting the exact commit SHA. Select **stage_release** and leave the digest empty. After all mandatory checks pass, a separate job with no source checkout attaches the ZIP, checksum and two synthetic panel previews to that draft. The previews come from app views before the capture test and contain only the built-in examples. This job cannot replace assets or publish the draft. Compare the two jobs’ SHA-256 notices with the uploaded asset digest before publication.

For a receiving-side check of the uploaded release, run **macOS compatibility** from the v0.2.0 revision and enter the 64-character SHA-256 from a trusted local build in **published_digest**. The workflow requires the tag to resolve to the checked revision, downloads the actual GitHub assets, compares the expected hash before extraction, and uses the downloaded executable for the focus, capture and video checks. An empty digest tests the runner’s own build.

### Streaming and account limits

`swift test` includes [connection tests](../Tests/CueCoreTests/ConnectionTests.swift). The [test helper](../scripts/test-stream.py) listens on a kernel-selected loopback port for each test and exits with the test. It uses no credentials. It requires a Python 3 interpreter. If local socket binding is denied, these three tests report a skip. Set `CUE_REQUIRE_LOOPBACK=1` for a mandatory run. The hosted compatibility job requires all three. The event-stream case splits fields and separators across HTTP chunks, withholds the terminal event, returns an out-of-range index and injects 401, 402, 429, 503 and 504 statuses. The cancellation case stalls for eight seconds after the first token. The client should stop before the server resumes.

The WebSocket case requires an exact generated 100 ms PCM pattern before sending a partial turn, a split question, another speaker’s contradiction and a quota error. The first complete answer, correction, clarification and quota stop must occur in order. These fixtures exercise transport and parsing. A successful run establishes no access to a provider account.

`cue-check --personal` alternates between two invented workspaces on the same meeting. Its 32 checks include introductions, priorities, aliases, tools, education, separate contributions and plans, shorter wording, excluded topics and disputed authorship. It fails on cross-workspace text, incorrect words or a missing clarification.

## Synthetic audio

The optional lab uses [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx), two Piper voices and local speech models. The download script checks SHA-256 values. Review the model cards before downloading or using the assets. The [Ryan model card](https://huggingface.co/rhasspy/piper-voices/blob/main/en/en_US/ryan/low/MODEL_CARD) lists a CC BY-NC-SA 4.0 dataset. [Amy’s card](https://huggingface.co/rhasspy/piper-voices/blob/main/en/en_US/amy/low/MODEL_CARD) refers to separate terms. Cue’s MIT license covers Cue’s code. Keep these third-party tools, recordings and test bundles local. They are excluded from the release.

```sh
./scripts/speech-assets.sh
python3 scripts/voices.py
python3 scripts/listen.py
.build/debug/cue-check --decoded .work/speech/batch-synthetic.json
python3 scripts/lead-in.py
```

The 16 kHz stereo fixture has seven timestamped turns and three overlaps. Each track has one known synthetic speaker. Speech recognizers receive audio and no reference words. The short test uses known boundaries. Whisper sees whole utterances. Zipformer gets 80 ms blocks. Both receive 500 ms of lead-in and 800 ms of tail silence. The independent sensitivity run adds 1.5 seconds to each clean clip’s lead-in.

`--decoded` creates a temporary Markdown file. After turn three, the harness atomically updates that file and reads it back. The production meeting engine must show the original answer, quote the new line and preserve the old revision, catch a dispute, accept a correction from the known speaker and answer the final ownership question. The command exits nonzero on a miss. These additional runs expose known failures. Inspect the trace and the returned status separately for each one.

```sh
.build/debug/cue-check --decoded .work/speech/batch-noise.json
.build/debug/cue-check --decoded .work/speech/streaming-synthetic.json
.build/debug/cue-check --decoded .work/speech/streaming-noise.json
```

### Apple speech and system model

On a logged-in Mac with the English speech asset installed, run the following after generating the fixture.

```sh
python3 scripts/native-lab.py
```

Open the printed **Cue Native Lab.app** in Finder and click **Run local comparison**. This app consumes only the generated clips and synthetic prompts. It needs no microphone or system audio. Wait for the result before scoring. If the system model is unavailable, inspect the speech files individually. Run `python3 scripts/native-lab.py --context` and open **Cue Context Lab.app** to compare 12 independent model prompts built from the six distinct caller lines.

```sh
python3 scripts/score-native.py
.build/debug/cue-check --decoded .work/native-lab/native-synthetic.json
.build/debug/cue-check --decoded .work/native-lab/native-noise.json
```

The command-line alternative `.build/debug/cue-check --native .work/speech` uses the individual clean voice files. A background shell can lack access to assets available to the logged-in app. Never report a failed availability check as a model response.

### From an audio sample to a visible answer

```sh
swift build -j 2
python3 scripts/window-lab.py --audio
```

Open the printed debug-only **Cue Window Lab.app** in Finder. It renders the actual windows at two sizes and in both appearances, feeds the generated tracks to the on-device transcribers at normal speed, rewrites a temporary note and captures the floating card when it changes. This test does not play the call or open an input device. Wait for the lab to close. Supply its adjacent `views` folder to `python3 scripts/check-frames.py`. Each condition should produce five readable frames. The checks include OCR, source revisions and a return to the correct personal claim after the dispute. Omit `--audio` for a visual check with no speech assets.

A Mac without English recognition assets can still test the renderer. Run `python3 scripts/window-lab.py --trace`, open the resulting test app and inspect the same timing files. [Replay.json](../Examples/Replay.json) holds only two synthetic recognizer traces from the continuous experiment. Cycle 1 is clean and cycle 6 has an inflection error. Times are relative to each exchange. The replay submits the original seven final events at their measured audio positions. It runs no recognizer and no partial updates. The reported question interval includes a scheduled delay. The final-to-frame and update-to-frame intervals measure the actual app on the test Mac, including the harness's 16 ms delay before taking a view snapshot.

The [compatibility workflow](../.github/workflows/compatibility.yml) runs timed finals separately. Its optional **speech** input uses two system voices on a disposable runner, tries to obtain the English speech asset there and fails if speech is unavailable. It never sends audio artifacts to GitHub. The runner generates its voices locally.

### Longer audio and text

```sh
python3 scripts/long-call.py --minutes 30
python3 scripts/answer-windows.py --require-batch
python3 scripts/stream-lab.py
```

Use the same WAV with both engines. The optional window answer check splits only at punctuation already present in each long decode. It uses the known order and timing of the seven scripted turns to repeat the file revision test once per distinct transcript. It counts repeats by frequency and reports unsegmented windows separately. It cannot measure endpointing or latency. The optional `--require-batch` flag fails on any missed batch exchange. The independent `check-cycles.py` test replays the measured Apple events and confirms the scorer rejects one missing question even with another complete exchange. The first command can be slow. The local recognizers load once each, process 30-second windows of each track and alternate clean and noisy exchanges. Whisper has a sub-30-second input limit. The harness drops only verified trailing zero samples and refuses to discard speech. Use `--engine none` to generate the long fixture without running the additional decoders.

Open **Cue Stream Lab.app** and click **Run continuous comparison**. Apple’s two analyzers stay alive for the entire file. This path has no turn boundaries. After completion, run the commands below using a single completed run in the lab folder. For multiple runs, pass the run ID to the scoring script and use its matching file.

```sh
python3 scripts/score-stream.py
.build/debug/cue-check --continuous .work/native-stream/*.cycles.json
```

The speech stage uses the uninterrupted stream. The decision replay resets context between repeated exchanges to avoid answering from an earlier copy. It prints all four conditions before failing a missing final, an overlap count other than three in any exchange, a missed decision or a false retraction. It scores both the fixture’s known remote speaker and an unidentified call mix. The latter should keep a dispute open. The separate `--soak 90` test retains rolling memory over 90 minutes of simulated timestamps with distinct project identifiers. Neither procedure proves uninterrupted hardware capture.

## Screen sharing

The WebRTC test requires a visible positive control on the sender, the receiving track and the decoded recording. In the white center of the synthetic slide it counts pixels darker than 195 on a 0–255 scale, including translucent midtones. More than 20% coverage is required for the visible control. A clean sample must stay below 9% and the header must still be present. The test challenges this detector with one visible card, one pale gray obstruction and a blank frame inserted separately in the middle of a clean sequence. Vision checks the slide title and card words on the designated samples. The pixel test is specific to this fixture.


- For a **single window**, choose **Sharing → One window → Run local check**. A successful result requires a readable positive control with the Cue card present. The received image and three movie samples must show the synthetic Orchard slide without the card. Both OCR and the dark area in the middle are checked. A blank frame fails.
- For **Presentation**, choose **Sharing → Several apps → Check Presentation**. This test routes just the synthetic slide through the live renderer. It inspects the actual output window and a silent recording. It does not capture your desktop or verify the production display filter with real applications.
- For **Zoom, Meet, Teams or a recorder**, choose **Show practice slide**. Share only the Orchard quarterly window. On a second device, check that the slide shows 24, 18 and 37 and that the dark Monday card is absent. Check the exported recording too. Repeat after moving the card, switching monitors and switching presenters. The practice slide closes after five minutes. This check has no automatic access to the meeting app or receiver.
- **For full displays, application groups, regions, mirroring or unknown modes**, use Share lock before sharing. Try the show shortcut, the Dock and a new question while locked. Nothing should reopen. Unlock from the menu after sharing. Locking and hiding leave the selected capture active. Use Pause to stop it.

For automation on a logged-in Mac, run these commands after a debug build.

```sh
python3 scripts/window-check.py
python3 scripts/window-check.py --share-probe
python3 scripts/window-check.py --through-presenter
```

The diagnostic controls only its own test windows. The separate `cue-check` executable inspects the received frames. Review the individual receiver steps in [the compatibility workflow](../.github/workflows/compatibility.yml). The status step requires both ScreenCaptureKit checks and the WebRTC receiver to succeed. A skipped or failed mode stays unverified.

### WebRTC receiver

On a disposable GitHub-hosted Mac, the compatibility workflow passes the synthetic ScreenCaptureKit images **and recordings** to [two aiortc peers](../scripts/rtc_call.py). [aiortc](https://aiortc.readthedocs.io/en/latest/api.html), PyAV and Pillow run in a temporary test environment with [pinned wheel hashes for the arm64 runner](../scripts/rtc-requirements.txt). They are not app dependencies. With no external signaling, STUN or TURN server, the sender transmits VP8 video to a second peer on the same machine. Corner markers separate the visible control, the direct window and Presentation, as well as still and movie inputs.

For each phase the receiving peer collects live video, writes 30 decoded frames to a lossless recording and reopens it. Three samples from different playback times and one live still go to the [test driver](../scripts/rtc-check.py). It checks each mode with a live and a recorded positive control. It then inserts a visible control into the final video sample and requires the same checker to reject it.

A separate **browser** workflow input exercises [Chrome](../scripts/rtc.mjs) with the same stills and MediaRecorder. On a hosted Mac, Chrome failed to establish a peer connection. Both ends remained in the initial ICE state with zero frames, so that path remains unverified. A successful WebRTC transport does not establish the capture source or composition chosen by Zoom, Meet or Teams.

## Alternatives, controls and failure cases

With Node 24 available, `scripts/compare-turns.sh` downloads the pinned NexQ turn policy into ignored storage and verifies its hash. With Cargo and Rust, the following commands build only NexQ’s English detector and compare both labeled sets. The proprietary Cluely application is not installed by any script.

```sh
python3 scripts/nexq-detect.py --corpus Examples/Questions.tsv Examples/Continuous.tsv
.build/debug/cue-check --detect Examples/Questions.tsv
.build/debug/cue-check --detect Examples/Continuous.tsv
.build/debug/cue-check --detect .work/detector/*/NexQ.tsv
```

Test only in a permitted environment with synthetic voices and no unrelated applications. Never intentionally exhaust a real quota.

| Trial | Acceptance check |
| --- | --- |
| Mic alone, call alone, both, one app | Confirm the chosen channels. Play a separate synthetic control outside the chosen app. An unexpected voice disqualifies that setup. |
| New participants, withdrawn agreement, denied microphone or screen access | Pause immediately. No late callback should restart capture. |
| Audio device changes, app exit, sleep or deadline | Stop with a visible explanation. Reselect and reconfirm. A format-conversion test cannot replace a device swap. |
| Outage, expired credential, 429 and mid-stream cancellation | Exclude the failed source or stop the selected provider. Suppress incomplete responses. Check the included scripted tests before any paid test. |
| Stale revision and disagreement | Refuse the stale replacement. Require a short clarification for independent conflicting evidence. |
| Deletion | Forget the turn and source. Search, preview and reopen evidence. No old wording should return. Delete saved test profiles and test keys separately. |

Report issues with the OS version, app version and synthetic reproduction steps only. Never attach private screenshots, account data, meeting recordings, key material or logs with personal paths.
