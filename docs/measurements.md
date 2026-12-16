# What the tests establish

See [the reader and compatibility checks](reading.md) for the full 0.2 criteria.

Cue recovered the intended answer on 30-minute and 90-minute synthetic calls with a known remote speaker. With an unidentified call mix it left a disputed release open. The experiment repeats a narrow script. One noisy short-call transcription lost a question. The native language model also repeated an obsolete date. Both failures are detailed below.

All audio came from synthetic voices. The test Mac used Apple silicon and macOS 27.2.1 under unusually high load. The hosted compatibility checks used macOS 26. The trials used no real meetings, personal notes, paid model requests or third-party meeting accounts.

## The 0.2 reader

The first [0.2 compatibility run](https://github.com/nazeeh111/Cue/actions/runs/49833023291) passed 104 tests including the three live loopback checks. It also failed the WebRTC positive control. The synthetic slide and the two ScreenCaptureKit movies passed, but the receiver did not recognize a deliberately visible card. That run cannot establish exclusion. Moving the measurement [before transmission](https://github.com/nazeeh111/Cue/actions/runs/49837252728) found just 19.9% coverage even before encoding. The detector counted only tones below 130. It now counts translucent midtones through 194 and tests a pale one-frame obstruction as well. The required coverage for detecting a visible control remains 20%.

The local clean checkout at `4929b8a` replayed saved synthetic recognition events through the new decision code. Both clean and noisy tracks produced all 90 source corrections and 90 spoken corrections with a known caller. With mixed callers Cue left all 90 spoken disputes open on each track. The median time to a first grounded line was 921 ms clean and 881 ms noisy using the recorded audio timeline plus the current decision time. This excludes new speech recognition, display rendering and any external service. The same checkout read both public GitHub revisions and passed 32 workspace checks. The command-line Apple Intelligence probe returned unavailable. The locked local session could not start the new live window lab.

## Earlier tests

The rest of this report describes the 0.1 series, including its original screenshots.

## Follow the correction

The microphone says “I built the search index.” The original [release line](https://github.com/nazeeh111/Cue/blob/0be9081d39e200cad96ff3de3276d76673e0c525/Examples/Rollout.md#L3) reports Friday. [The same line in a later commit](https://github.com/nazeeh111/Cue/blob/9aa0556322fcfe1cd8f9b8d0e12863445ed3a522/Examples/Rollout.md#L3) schedules Monday. Only the team clause changes. The corrected answer is shown below.

> I built the search index. The team plans to ship search on Monday.

When an independent voice says the team shipped yesterday, Cue offers a clarification.

> Can we confirm whether this is live or still planned?

The [audio replay](testing.md#synthetic-audio) changes a temporary Markdown file after turn three. A separate [revision check](testing.md#clean-developer-run) reads the two public GitHub commits and inspects the file path, SHA and line. The spoken retraction is a third event. The caller who made the disputed claim can retract it. An unidentified voice cannot clear another person’s evidence.

## Thirty minutes of continuous speech input

Two [Apple speech analyzers](https://developer.apple.com/documentation/speech/speechanalyzer) processed a single 16 kHz stereo file in real time, one per channel, without turn boundaries. The file contains 60 exchanges of seven turns each. Each exchange begins one to six seconds into a 30-second interval. The same voices alternate between clean audio and deterministic noise. There are three engineered overlaps per exchange.

The 1,800-second stream completed in **1,800.37 seconds**, including 0.19 seconds of startup. It produced 3,992 interim updates and **420/420 final turns**. In submitted audio time the median delay from the recognizer’s estimated end of speech to a final turn was 0.94 seconds. The 95th percentile was 1.00 second.

| Recognition path | Clean word edits / 1,410 | Noisy word edits / 1,410 | Clean / noisy correction markers |
| --- | ---: | ---: | ---: |
| Apple, both tracks continuously | 0 (0%) | 15 (1.06%) | 30 / 30 |
| Zipformer 20M, streaming blocks inside separate windows | 100 (7.09%) | 160 (11.35%) | 30 / 30 |
| Whisper tiny.en, batch windows | 30 (2.13%) | 30 (2.13%) | 30 / 30 |

Each marker column has 30 opportunities per condition. The last two tests used one CPU thread, 60 windows per condition and no wall-clock pacing. Zipformer took a median 62.46 seconds per clean 30-second channel and 60.37 seconds per noisy channel. Its respective p95 times were 79.78 and 86.96 seconds. Whisper took a median 69.69 and 65.98 seconds, with p95 at 93.09 and 101.04 seconds. The first batch attempt reported tail truncation. The rerun removed only verified trailing zero samples. SHA-256 matched both the original WAV and earlier Zipformer output. The Apple and offline tests used different execution schedules. A recognized marker alone cannot establish a correct answer.

There was a failure behind the identical Whisper error rates. The [punctuation check](../scripts/answer-windows.py) used the known channel timing and the words returned by each recognizer. Whisper’s output had sentence boundaries in 60/60 exchanges. It produced just two distinct transcripts. All 30 clean exchanges and only 10 of 30 noisy ones initially passed every decision. In the 20 remaining cases it transcribed the report as “The team ship search yesterday.” Cue now treats the missing verb ending as a warning. The same two transcripts passed all five decisions across 30/30 clean and 30/30 noisy exchanges when weighted by frequency. This was a retest on examples used in development. Zipformer returned unpunctuated windows. No turn-level answer score is available for that output.

The [decision replay](../Sources/CueCheck/Continuous.swift) reuses these Apple finals verbatim and injects one note change per exchange. It resets context between repeated exchanges to prevent borrowing evidence from a previous iteration. Two interpretations of the exact same remote audio show why speaker identity matters.

| Cue behavior | Clean, one known caller | Noise, one known caller | Unidentified mix, both conditions |
| --- | ---: | ---: | ---: |
| Correct first answer | 30/30 | 30/30 | 60/60 |
| File correction with prior proof | 30/30 | 30/30 | 60/60 |
| Dispute caught | 30/30 | 30/30 | 60/60 |
| Accepted spoken retraction | 30/30 | 30/30 | 0/60 by design |
| Correct answer to the separate design question | 30/30 | 30/30 | 60/60 |
| Overlaps detected | 90/90 | 90/90 | 180/180 |
| Visible text changes | 150 | 150 | 247 |

The first version caught only 25/30 noisy disputes. Some recognitions turned “search” into “searched”. Cue now uses a narrow variation match to **flag a potential conflict**. It keeps the quote unchanged. These are results on the same examples used for that fix. The first overlap pass found 83/90 in noise. A late middle turn overlapped both neighbors, and the arrival-order check stopped at the first match. Ordering turns by speech time recovered all seven with the original 120 ms threshold. Retested on the same exchange, all six delivery orders produce the same markings. Channel identity is supplied by the fixture. Accuracy of speaker diarization within a group call remains unmeasured.

With one known caller, the median time from the labeled end of the first question to the evidence decision was approximately 1.00 second clean and 0.88 seconds with noise. The p95 values in one replay were 1.24 and 1.28 seconds, with 30 answered questions per condition. This combines submitted audio time with measured decision time. It excludes window drawing, reading and reaction. A shorter time after an utterance can reflect a different estimated boundary.

## Ninety minutes of continuous speech input

The release check extended the same synthetic fixture to 5,400 seconds. Two on-device analyzers returned **1,260 final turns** and 11,980 partial updates in 5,400.48 seconds including 0.34 seconds of startup. Final detection lag relative to the estimated end was 0.92 seconds median and 1.00 second p95. The recognizers made zero edits across 4,230 clean words and 45 across 4,230 noisy words (1.06%). The input SHA-256 was `9c47e6a27b195eea3792aefcaadd3325c25a586612904134b834752dc7f5dced`.

The clean-checkout replay found all 540 scripted overlaps. The initial answer, file correction, dispute and independent design answer each passed in all 180 exchanges. Known-speaker retractions were accepted 180 times. All 180 unidentified-speaker retractions kept the conflict open. The superseded Friday claim never returned. The median end-of-question to decision interval was 921 ms clean and 880 ms noisy with a known caller. The respective p95 values were 1,241 ms and 1,281 ms.

The recognizers stayed active across the whole file. The scorer reset context between the repeated exchanges, using the same script, speakers and noise pattern as the shorter experiment. This tests endurance and correction behavior. It cannot establish accuracy on unfamiliar calls, transport costs, speaker identification or physical audio-device changes. To repeat, use [the longer audio procedure](testing.md#longer-audio-and-text) with `--minutes 90 --engine none` and run the native stream and scoring steps.

## Seven-turn speech comparison

This shorter test gives each recognizer the same seven isolated turns with known boundaries, 47 words in all. The noise variant adds seeded uniform samples in the range ±500 to signed 16-bit audio. Timing below is per clip, without live pacing. The local alternatives use sherpa-onnx 1.13.8 with 500 ms of lead-in and 800 ms of tail silence. Zipformer receives 80 ms blocks. Whisper processes a whole utterance. Neither is bundled with Cue.

| Engine | Audio | Word edits / 47 | Median finish | Slowest | Corrected file answer | Complete replay |
| --- | --- | ---: | ---: | ---: | --- | --- |
| Apple SpeechAnalyzer | Clean | 0 | 0.35 s | 1.18 s | Yes | Passed |
| Apple SpeechAnalyzer | Noise | 1 | 0.37 s | 0.46 s | Yes | Passed |
| Whisper tiny.en int8 | Clean | 0 | 20.14 s | 32.63 s | Yes | Passed |
| Whisper tiny.en int8 | Noise | 3 | 23.19 s | 31.72 s | Yes | Failed |
| Streaming Zipformer 20M | Clean | 20 | 4.34 s | 7.27 s | No | Failed |
| Streaming Zipformer 20M | Noise | 21 | 5.12 s | 6.75 s | No | Failed |

The Apple clips produced 69 and 68 updates with median first updates at 140 and 146 ms. Whisper’s noisy “ships … yesterday” now triggers the dispute. Its final question became “To design the export panel.” Cue missed that question. A separate Zipformer run with 1.5 seconds of additional lead-in recovered the first question and missed the spoken correction marker. Segmentation changes the outcome.

| Generated input | SHA-256 used for these trials |
| --- | --- |
| Clean | `bf8c26d123fba801622d04de9361369a9a4c7af8309352116a3205248053bd52` |
| Noise | `6172158d1ce801d5fa94e576d92b9b4c6a4ab8b3e650a05fd521209b4c38d2ec` |
| Thirty minutes | `795e7b575dcbd5b6c51ebf63c302a818dce69cefa0d7c6652e48da9b52a22607` |

Synthesis can vary. Reuse the same local WAV files for all engines in each trial. The [test guide](testing.md) explains how to generate them without distributing voices, audio or model files.

## From the question to the floating card

A signed debug lab processed the clean and noisy stereo fixtures on a logged-in Mac through the two production Apple speech lanes. It delivered the audio in paced blocks, changed a real temporary note, drew the native overlay and used Vision to read the actual view images. No microphone or system output was recorded. Each of four runs produced seven final turns, 66 partial updates and three overlaps. All five screen states passed in each run.

| Visible answer | Updated note | Unresolved disagreement |
| --- | --- | --- |
| ![Initial Friday answer on the floating overlay](first-answer.png) | ![Monday plan replaces the reported release](overlay.png) | ![The overlay asks whether the release is live or planned](dispute.png) |

| Input and pass | End of question to final | Final to drawn reply | End of question to drawn reply | Note write to drawn correction |
| --- | ---: | ---: | ---: | ---: |
| Clean synthetic call | 1,831 ms | 263 ms | 2,094 ms | 173 ms |
| Noisy synthetic call | 1,782 ms | 235 ms | 2,016 ms | 127 ms |
| Clean after highlight fix | 1,751 ms | 171 ms | 1,922 ms | 173 ms |
| Noise after highlight fix | 1,779 ms | 131 ms | 1,910 ms | 170 ms |

The timer starts when the block containing the labeled end of the question is submitted. The last stage includes a 16 ms wait for layout. It ends after the view is drawn into a bitmap, before PNG encoding or OCR. The screen check reads the first answer, revision, conflict, spoken correction and separate export answer. The note is read immediately in this test. Automatic refresh can add a polling interval. The initial screen review found that credit for the index could be highlighted after a caller withdrew a disputed release. The repeat run required emphasis to stay on the corrected team statement and rejected obsolete Friday text. Four measurements cannot establish typical latency or a human’s time to decide what to say.

The temporary note changed at line 3 from `44dd0b00…` to `8a95a6f7…`. These are file content digests. The linked GitHub commits use different identifiers. The downloadable rehearsal simulates turns and can speak them with a system voice. The [audio lab](testing.md#from-an-audio-sample-to-a-visible-answer) is the recognition experiment.

### Hosted replay

The [macOS runner](https://github.com/nazeeh111/Cue/actions/runs/49494995091) generated two system voices but lacked the English recognition asset. The separate [timed final-event replay](https://github.com/nazeeh111/Cue/actions/runs/49503804584) ran with measured on-device timestamps. Both sequences yielded five readable states each. Time from final text to drawn reply was 226 ms clean and 168 ms noisy. The note correction appeared in 109 ms and 210 ms. These figures exclude live recognition. That run’s experimental browser video step timed out. Its individual results are separate.

### Reaching the other side

The [hosted Mac check](https://github.com/nazeeh111/Cue/actions/runs/49510025225) launched the packaged app, checked focus and sampled two ScreenCaptureKit paths. First it captured an individual slide window with a separate Cue card floating over it. It then captured the Presentation window showing a synthetic slide through the real video renderer. Both runs observed a visible positive control. Text recognition and center brightness found the slide without the card in each received image and three movie samples per mode.

[Two aiortc peers](../scripts/rtc_call.py) on the same host transmitted the measured frames over WebRTC using VP8. The receiving peer saw 166 incoming RTP packets and 101 decoded frames in this run. It recorded 30 frames per phase, then decoded and sampled those recordings. The visible control survived compression and playback. A deliberately injected leak failed the check. Both clean modes passed. This test measures a controlled video path with synthetic windows.

A separate [headless Chrome attempt](https://github.com/nazeeh111/Cue/actions/runs/49506880674) transferred zero frames. The browser peers remained in the initial ICE state. That path has no passing result.

No test measured a live Zoom, Teams or Meet call or another person's display. The production display filter with unrelated apps, full desktops, regions, mirrored displays, hardware capture and third-party recorders remain unverified. Use **Share lock** before sharing an entire desktop. It hides Cue windows and leaves audio running. [Test a specific receiving setup](testing.md#screen-sharing).

## Native assistance and alternatives

We evaluated components for which we had reproducible inputs. A winner for a full call would require comparable access to every product, identical input routing and independent judgments of the resulting answers.

### Apple’s system language model

A signed foreground app exercised [Foundation Models](https://developer.apple.com/documentation/foundationmodels) on the same Mac. A background availability check had failed to generate an answer. The [lab](../scripts/native-lab.swift) asks for brief, supported first-person speech, gives explicit revision and conflict rules and records first and final output separately.

The first eight cases used a single conversation for the first four and a fresh session for each remaining prompt. The model handled the first answer, kept Friday after both the revision and the dispute, then changed to Monday after the retraction. It declined to confirm deployment from a commit. It invented a review role, selected one of two incompatible measurements and appended a question to an approved introduction. Median first output took 3.10 seconds and median completion took 3.52 seconds. The maximum was 350.20 seconds on the loaded host. No timeouts were dropped.

A second run used [12 independent prompts](../scripts/context_prompts.py) with fresh context built from the distinct remote phrases in the continuous stream. It produced 49 updates with a 1.39-second median completion and 7.35-second maximum. The first answer was correct. All ten cases involving the newer note, dispute or retraction repeated the old Friday status. The last question identified the correct design work and added unrelated rollout details. These observations apply to the tested prompts and system model. Cue keeps the optional model’s output confined to selecting supporting evidence.

### NexQ

We ran [NexQ’s pinned English question detector](https://github.com/naxhq/NexQ/blob/c756e9f796adffd3b4f5154049877b80e618836a/src-tauri/src/intelligence/question_detector.rs) in isolation. The [reproduction scripts](testing.md#alternatives-controls-and-failure-cases) verify the upstream revision and leave the dependency outside the app. See the [hosted comparison](https://github.com/nazeeh111/Cue/actions/runs/49477984874).

| Corpus and detector | Questions caught | False triggers | Questions missed | Correct silence |
| --- | ---: | ---: | ---: | ---: |
| [48 Cue examples](../Examples/Questions.tsv) · Cue | 24 | 0 | 0 | 24 |
| 48 Cue examples · NexQ | 19 | 6 | 5 | 18 |
| [240 remote turns](../Examples/Continuous.tsv) · each detector | 120 | 0 | 0 | 120 |
| 78 NexQ examples · NexQ | 36 | 9 | 5 | 28 |
| 78 NexQ examples · Cue before tuning | 35 | 12 | 6 | 25 |
| 78 NexQ examples · Cue after tuning | 40 | 0 | 1 | 37 |

The 240 turns reduce to six distinct phrases. The upstream corpus includes documented misses. Each project has examples familiar to its authors. Tuning on them makes this a regression suite.

Over 90 synthetic cycles the pinned [early-answer policy](https://github.com/naxhq/NexQ/blob/c756e9f796adffd3b4f5154049877b80e618836a/src/lib/autoAnswer.ts) requested 270 answers, including 90 replacements, withdrew 90 and suppressed 90 duplicates. Cue’s final-turn policy produced 90 answers, suppressed 90 duplicates and answered zero incomplete questions. This comparison supplies the turn labels. It cannot establish network usage, speed or visible distraction in the NexQ app.

### Cluely and full application trials

[Cluely’s Live Insights guide](https://docs.cluely.com/feature/liveinsights) and [pricing](https://cluely.com/pricing) informed the requirements for modes, quick responses and setup. There was no Cluely desktop trial or comparable NexQ deployment. Neither service was billed for this comparison. A vendor claim does not verify receiver privacy, latency, correctness or cost for a specific call.

## Personalization, distraction and recovery

### Two different workspaces

The [personalization trial](../Sources/CueCheck/ProfileTrial.swift) asked 16 questions each in two fictional workspaces on the same meeting object. The questions used aliases, role and priority fields, an introduction, long and short approved answers, a personal contribution, team plans, blocked topics and another person’s claim. The evaluator checked exact wording for answers and required a question with the expected evidence count for clarifications. It also searched the current and previous proof for the other project’s name.

The first run of this harness against [57a0448](https://github.com/nazeeh111/Cue/commit/57a044880dcb1f8439f42cd0a6321998b8ae9e1d) passed 28/32. An approved response overrode a caller’s different attribution twice, and an explicit denial of design work went unrecognized twice. After the [credit check](../Sources/CueCore/Credit.swift) the same cases passed 32/32, including 24 exact answers and eight clarifications. Neither run showed the other project’s name. This checks two names and a fixed set of statements. It cannot establish complete data isolation or match a real person’s conversational style.

### Ninety minutes of events

A [compressed 90-minute timeline](../Sources/CueCheck/Soak.swift) keeps rolling session memory and uses a different project identifier each minute. In one [tested revision](https://github.com/nazeeh111/Cue/commit/b795ec7f462139bc0b72f9cabedb0b9fcd3b0b93) the script measured 90/90 exact answers, 90/90 paired personal and team citations, 90/90 updated answers, 90/90 clarifications, 90/90 suppressed duplicates and zero obsolete or exposed replies in the scripted hidden and paused checks. It counted 450 visible changes, including necessary corrections. Median synchronous decision time after final text was 3.17 ms, p95 was 126.52 ms. Recognition, optional model ranking and drawing are outside this timer.

[Profile tests](../Tests/CueCoreTests/ProfileTests.swift) cover scoped personal answers. [Recovery tests](../Tests/CueCoreTests/BoundaryTests.swift) exercise source regression and attribution. [Transport tests](../Tests/CueCoreTests/TransportTests.swift) inject cancellations, response limits and service failures. [Audio tests](../Tests/CueCoreTests/AudioTests.swift) exercise input handling without real participants. These measure specific failures and recoveries. No physical device swap, external account outage, actual exhausted quota or blinded human reading study was performed.

### Loopback transport

The local command environment denied socket binding, so its three live connection tests were skipped. The [hosted Mac](https://github.com/nazeeh111/Cue/actions/runs/49503804584) required the same tests. A temporary local WebSocket received the exact generated 100 ms PCM block before returning partial speech, a split question, a speaker change and a quota failure. The complete question arrived in 35 ms. The HTTP simulator split an event stream across chunks, returned an invalid index, ended a partial response and tested five HTTP errors. The valid response took 95 ms. Cancellation took 9 ms during an eight-second stall. These are single transport observations with a scripted server. They include no inference or provider connection.

A signed app also verified the Apple model using a small selection request. No live Codex, OpenAI API, Ollama or Deepgram account was verified in this environment. A local sign-in check could not access the protected Codex credentials. No login files were imported. A real service requires a successful user-selected verification or a separately consented audio connection.

## Cost

The synthetic runs incurred **zero paid transcription or language-model requests**. This excludes the computer, power, bandwidth, development time and hosted test infrastructure. There is no measured third-party bill.

An example uses the [Deepgram pay-as-you-go table](https://deepgram.com/pricing) checked on 15 December 2026. At the promotional monolingual Nova-3 rate of $0.0048 per minute and speaker labels at $0.0020 per minute on the call channel, 90 minutes with both channels gives `180 × $0.0048 + 90 × $0.0020 = $1.044`. Confirm the account rate, [data-use opt-out](https://developers.deepgram.com/trust-security/your-data), credits and any model requests separately. This calculation is a planning example.

## Repeating a full comparison

Use separate clean workspaces, the same approved profiles, generated two-channel WAV, known reference phrases and timed revision changes. Record the machine, versions, provider settings, permission choices and actual charges. Randomize product order. Inspect a positive control and the shared slide on a separate receiver. Test a noisy block, route change, stale source, outage and simulated quota failure. Never use a real meeting to exercise a failure.

For every question, keep misses and timeouts in the denominator. Measure from last speech sample to the first complete supported sentence that remains readable. Have an independent reader score actor, action, status, numbers, approved phrasing, citations and whether they would speak it unedited. Count unsupported claims, changes while reading, lost prompts, recovered interruptions, focus changes and seconds of downtime. Record actual provider costs per supported answer. Keep data from any private environment out of issues, Git, builds and test artifacts.

[Reproduce the checks](testing.md) · [Review the specification](product.md) · [Inspect the data controls](privacy.md)
