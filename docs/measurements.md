# What the tests establish

The test material is synthetic. The two voices are generated locally. There is no recording of a person in this project. No consumer account, real meeting or external transcription purchase was used.

## The corrected answer

The original [release line](https://github.com/nazeeh111/Cue/blob/0be9081d39e200cad96ff3de3276d76673e0c525/Examples/Rollout.md#L3) says the team shipped on Friday. [The newer line](https://github.com/nazeeh111/Cue/blob/9aa0556322fcfe1cd8f9b8d0e12863445ed3a522/Examples/Rollout.md#L3) instead schedules Monday. The speaker owns the index. Only the release clause should change.

> I built the search index. The team plans to ship search on Monday.

An independent caller saying the release already happened leads to a question.

> Can we confirm whether this is live or still planned?

The injected note update tests file refresh after the third decoded turn. It is a separate event from the fifth turn, when the caller corrects their own statement. Both recovery events occurred with the clean batch transcript. With noise, the batch recognizer changed “shipped” to “ships”. Cue missed the dispute, even though the file correction worked. This is an important failure. Check the exact quote before speaking.

## Recognition experiment

One short 16 kHz, two-channel call has seven turns, 47 reference words and three engineered overlaps. The noise variant adds seeded independent uniform samples in the range ±500 to signed 16-bit audio. Both use the same boundaries and channel labels. Neither word error rate nor the overlap count measures diarization. The whole test fits in roughly 18 seconds of audio. It does not measure a long audio session.

Measured on an arm64 macOS 27.2.1 host with unusually high load. These initial measurements use sherpa-onnx 1.13.8 and one CPU thread. Each model loaded once, then decoded all 14 clips in sequence, clean first. No wall-clock pacing. The 80 ms online blocks and the batch clips both include 500 ms of lead-in and 800 ms of tail. The test includes conversion from speech to text and excludes network transport, display and TTS. Timing does not transfer to the bundled Apple and Deepgram adapters.

| Test recognizer | Audio | Word edits / 47 | Median decode | Maximum | File corrected | Caller dispute caught |
| --- | --- | ---: | ---: | ---: | --- | --- |
| Whisper tiny.en int8 | Clean | 0 | 20.14 s | 32.63 s | Yes | Yes |
| Whisper tiny.en int8 | Noise | 3 | 23.19 s | 31.72 s | Yes | No |
| Streaming Zipformer 20M | Clean | 20 | 4.34 s | 7.27 s | No | No |
| Streaming Zipformer 20M | Noise | 21 | 5.12 s | 6.75 s | No | No |

The first streaming run missed the question opening. A separate sensitivity run added 1.5 seconds of silence at each clean clip's start. This recovered the opening and the question. It still omitted the spoken correction marker. Performance depends on segmentation. No unmeasured word replacements are inserted in the decoder.

The file checksums for this particular run are listed below. Synthesizer output can vary, so use the same generated WAV for both recognizers when repeating the comparison.

| Input | SHA-256 |
| --- | --- |
| Clean | `bf8c26d123fba801622d04de9361369a9a4c7af8309352116a3205248053bd52` |
| Noise | `6172158d1ce801d5fa94e576d92b9b4c6a4ab8b3e650a05fd521209b4c38d2ec` |

## Decision time and interruptions

An initial `cue-check --soak 90` run compressed 90 minutes of timestamped events. Each minute repeats a fixed scenario with a different project identifier. The script observed 90/90 expected initial answers, 90/90 paired personal and team citations, 90/90 corrections, 90/90 clarifications and 90/90 suppressed duplicate questions. It counted 450 visible text changes, including expected corrections and clarifications. No card was visible in the 90 hidden and paused checks. One held question or change counts once, independent of user reading time. See [the executable scenario](../Sources/CueCheck/Soak.swift).

The first run's synchronous decision time after final text was 5.13 ms median and 308.01 ms p95. These figures omit input, network, recognition, model ranking, rendering and human reaction. The exact-answer check is a regression test with repeated sentence structures. The update count is a distraction proxy. Personalization here means attribution to the right speaker and work, without a claim about style matching. No human usability score or production reliability can be inferred.

## Comparison limits

| System | Evidence available | Missing comparison |
| --- | --- | --- |
| Cue | Synthetic audio, text replay, overlapping turns, stale revisions, consent, cancellation, format changes and injected failures | Full hardware call under load, human time to usable speech, physical device swaps and real quotas |
| [Cluely](https://cluely.com/) | Vendor describes in-call answers and a hotkey | No independently measured call, receiving device or billing record |
| [NexQ](https://github.com/naxhq/NexQ) | Pinned [turn policy](https://github.com/naxhq/NexQ/blob/c756e9f796adffd3b4f5154049877b80e618836a/src/lib/autoAnswer.ts) exercised in isolation | No desktop/provider comparison or measured answer quality |
| Apple [SpeechAnalyzer](https://developer.apple.com/documentation/speech/speechanalyzer) and [Foundation Models](https://developer.apple.com/documentation/foundationmodels) | Availability and a synthetic generation probe | The command-line test context lacked the English recognition asset. Generation failed even with a positive availability report. |

The isolated NexQ test feeds an early question, resumed speech, another early question, a more complete ending and a duplicate ending. Across 90 cycles its decision function requested 270 answers, 90 of which replaced earlier answers. It withdrew 90 and ignored the duplicate 90 times. The trigger labels were supplied to the function. These are decisions, not observed requests, visible panels or end-to-end timings. Cue delays its automatic answer until a final turn. Run `scripts/compare-turns.sh` after building with Node 24 available. The upstream file is pinned and hash-checked. It stays outside the repository.

## Cost

Synthetic recognition and local rule checks made zero paid provider calls. Hardware, power, bandwidth and setup time were not priced. [NexQ](https://github.com/naxhq/NexQ) offers local operation and configurable providers. [Cluely's pricing page](https://cluely.com/pricing) lists a free option and subscriptions. Neither was charged for this evaluation. Check each service's terms before a live comparison.

As an example, the [Deepgram pricing page](https://deepgram.com/pricing) listed monolingual Nova-3 at $0.0048 per minute plus $0.0020 for speaker diarization on the pay-as-you-go schedule when checked. Two separate 90-minute streams at those example rates would cost $1.224 before credits, rounding or other services. This is a planning estimate. Verify the account's actual streaming rates.

## Reproducible comparison protocol

Use the same generated two-channel audio, the same source revisions and a fresh workspace per application. Only use providers approved for the trial. Disable unrelated apps and inputs. Record model IDs and actual charges separately. Use a second receiver with the synthetic slide before each test. Exercise a noise block, a route switch, a deliberately outdated status, a network interruption and simulated quota failure. Never exhaust a paid quota for a test.

For each question measure from the last audio sample to the first complete, stable, usable answer. Score each clause against the exact revision and speaker, count unsupported assertions, unnecessary updates, lost or repeated prompts, recovered interruptions and elapsed downtime. Require a second reader to assess whether the answer is speakable. Report missing responses and the denominator alongside latency. Log costs from the provider's billing record. Keep the result local if it contains any private content.

[Reproduce the local checks](testing.md)
