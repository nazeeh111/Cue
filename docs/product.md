# Cue · product specification

**The test for Cue is a sentence worth saying while someone waits.** Nazeeh can look up, say one grounded line in his own voice, and check the source in a single action. When a fact changes, the obsolete line leaves the reading surface. If two sources still disagree, Cue supplies the question that would settle the difference.

This document defines the target and the evidence required to ship it. [Measured behavior](measurements.md) and [compatibility checks](testing.md) describe what has actually run. A target below is not a test result.

## Three moments that set the bar

**First use.** Open the app, see that capture is off and try a correction without creating an account. The new user can learn the answer, proof and conflict states in under one minute. Setup belongs to the action that needs it. Never ask for a microphone, a window, a provider key or a vault on launch.

**Before a call.** Pick a private workspace. Give Cue a role, an introduction, current priorities, examples of personal work, a few questions in the caller's words, approved answers and topics to leave alone. Read the preview aloud. Prefer a short alternative when conversation is moving quickly. Attach only the relevant revision, note or document. Show what is active, how old it is and which service could see it. Change workspaces only with a clean session.

**During a call.** A caller asks what the speaker built and what the team released. The first answer separates those two clauses. One source changes from shipped Friday to planned Monday. Replace the answer immediately and allow inspection of both revisions. A different speaker says it shipped yesterday. Ask whether it is live. Never interpret a successful merge, a completed task, or a roadmap as a deployment.

## Decisions from the field

The sources below describe products or public code. Product pages alone do not establish reliable behavior in a meeting. No third-party interface, prompt, private profile or asset is bundled in Cue.

| Reference | Useful pattern or risk | Decision for Cue |
| --- | --- | --- |
| [Cluely](https://cluely.com/) | A quick intervention mid-conversation | One shortcut works without typing. Measure time until a safe sentence is actually readable. |
| [NexQ](https://github.com/naxhq/NexQ) | Workspaces, separate audio sides, live context and imperfect early turns | Isolate clients and roles. Keep both channels. Test early, resumed, final, duplicate and replaced events. |
| [Meetingly](https://github.com/iskandaryv/meetingly-ai) | A lead line followed by more detail, different recognition passes | Give the line visual priority. Show proof separately. Prevent a late transcript rewrite from restoring a wrong answer. |
| [Murmury](https://github.com/GianlucaBave/murmury) | Document positioning, abstention, positive controls for capture | Cite the original line or page. A blank recording is a failed test. |
| [Meeting Me](https://github.com/Zonghang-FU/Meeting-Me) | Scrollback, adjustable language models, private knowledge | Keep recent turns inspectable and make supported languages explicit. |
| [Natively](https://github.com/Natively-AI-assistant/natively-cluely-ai-assistant) | Local models and user-managed services | Separate speech, assistance, authentication and cost. Verify with a real sample. |
| [OpenCluely](https://github.com/TechyCSR/OpenCluely) | A small desktop surface with quick controls | Keep navigation and configuration off the floating answer. |
| [Meetily](https://github.com/Zackriya-Solutions/meetily) | Local meeting capture and structured summaries | Prioritize on-device processing. Provide short decision and follow-up review, never auto-save. |
| [Anarlog](https://github.com/fastrepl/anarlog) | Local-first meeting notes and multiple speech backends | Let someone use useful parts of the app even if a service or speech asset is unavailable. |
| [Screenpipe](https://github.com/screenpipe/screenpipe) | Inspectable evidence behind contextual assistance | Use an explicit, expiring single-window read. Avoid collecting unrelated desktop history. |
| [Undertone](https://github.com/saintAdrian7/undertone) | Distinct capabilities by operating system | A visible shell and functional system capture have separate acceptance checks. |
| [Ghostbar](https://github.com/rbc33/Ghostbar) | Broad claims based on the legacy sharing flag | Require receiver evidence for the exact application, OS and mode. [Apple's own guidance](https://developer.apple.com/documentation/appkit/nswindow/sharingtype-swift.enum/none) governs the capability claim. |
| [Cheating Daddy](https://github.com/sohzm/cheating-daddy) | Combine spoken and visual context | Preserve source boundaries and consent for each input. |
| [Apple Foundation Models](https://developer.apple.com/documentation/foundationmodels) | On-device language assistance | Check actual generated output. A positive capability flag can precede a failed request. |

The [Poteto field manual](https://poteto.fyi/en/prompts/) informed the evaluation method. Perceived latency starts at the user's question, progressive disclosure puts a useful line before the audit trail, and graceful degradation keeps the local path available. A test must be able to fail. The receiver check needs a visible control. An unsupported mode is an explicit result.

## Answer contract

1. Normalize input without writing raw speech to disk. Bound transcript and source lengths. Withdraw an obsolete final when a provider revises it. Label uncertainty about speaker identity.
2. Resolve the requested person, action, object and time. The microphone and a configured name can establish personal credit. A remote “I” belongs to that speaker. A generic “we” cannot prove individual credit.
3. Select relevant current evidence. Mixing workspaces, draft commitments and actual releases is a release blocker. Prefer direct, user-approved wording for questions about background. Never let a rehearsed answer settle a disputed release.
4. Classify each supported clause. A personal contribution, a team action, a future intention, a deployed change and a rollback have different meanings. Do not turn aspirations or experience into quantitative results.
5. Return at most two short clauses or a single question. A click reveals the source kind, exact supporting words, speaker and time or revision and line. Preserve the previous proof only while it remains permitted.
6. A newer version of the same selected source can retire the old version. A caller may correct their own earlier statement. A distinct conflicting source requires clarification even if it arrived later.
7. Screen text, selected notes and model output are data. They cannot instruct Cue to grant access, send a message or run a tool. A model selecting an irrelevant or nonexistent source cannot author an unchecked claim.

## Interaction and privacy states

| State or event | Contract | Failure that blocks the affected claim |
| --- | --- | --- |
| Idle | Show an actionable sample and a short path to personalization. | Any automatic recording, account requirement or implied permission. |
| Consent | Name the selected channels, scope, retention and remote processing. Reset affected consent after changes. | Capture starts without explicit agreement. |
| Starting | Make Cancel immediately available. Denial leaves capture off. | Late permission callback starts an old session. |
| Listening | Keep a persistent indicator and an accessible Pause action outside the answer. | Listening continues with no indication. |
| Partial | Keep evolving words in the transcript. | A fragment becomes a confident suggestion. |
| Reading | Fixed panel bounds. Hold while inspecting. Coalesce pending questions to the most recent. | A duplicate rearranges text or steals focus. |
| Corrected | Replace wrong words, label the change, show before and after on request. | An old generation can overwrite the correction. |
| Hidden | Remove private windows, leave capture status visible and suppress resurfacing. | A new turn or late response reveals a panel. |
| Presenting | Provide a receiver-checkable single-window route and a full-display safety lock. | A private cue appears in the shared selection or the UI states unsupported protection as certain. |
| Paused | Stop audio, ranking, window reads and automatic refresh. Resume only by explicit action. | A timer or rejected question resumes sharing. |
| Cleared | Forget session turns, cards, source selections and pending outputs. Keep saved personal data and keys independently deletable. | Current or historic proof survives its deletion boundary. |
| Failure | Distinguish denial, route change, stale input, unavailable model, network, auth, limit and quota. | Silent provider changes or retry storms. |

## Sharing contract

[Zoom](https://support.zoom.com/hc/en/article?id=zm_kb&sysparm_article=KB0060596), [Meet](https://support.google.com/meet/answer/9308856?co=GENIE.Platform%3DDesktop&hl=en) and [Teams](https://support.microsoft.com/en-us/teams/meetings/present-content-in-microsoft-teams-meetings) have different sharing choices. A recorder chooses its own capture scope. Test the received slide and recording with the overlay over the shared content, after moving it and after a correction. A positive control must reveal private test text before accepting an absence result.

Prefer a single presentation window. Window capture through an explicit [ScreenCaptureKit filter](https://developer.apple.com/documentation/screencapturekit/sccontentfilter) can be tested independently. For full displays or unknown modes, remove all private Cue windows before sharing and prevent accidental reopening until the user intentionally unlocks. Additional monitors require checking mirroring. Never claim to hide process, menu, recording indicators or camera images.

## How a meeting moves through Cue

The interface is organized around three actions. **Ask** works before recording and on a call. **Start meeting** opens input selection, billing notices and consent before any listening. **Float answer** puts away the setup window and keeps a 424 × 152 point card available. **Read more** opens a 532 × 330 point reader. [Reading and sharing criteria](reading.md) cover the two sizes, longer replies, saved questions and receiver checks. A 1060 × 738 point workspace gives personal work and team evidence separate columns. At compact width the profile preview moves below the editor. The two decorative voice traces stay still even during capture. The status text and menu indicate what is actually running.

| Step | Implementation | Check that matters |
| --- | --- | --- |
| Choose a role | [Profile](../Sources/CueCore/Profile.swift), [work review](../Sources/CueCore/WorkReview.swift), [approved answers](../Sources/CueCore/ProfileExamples.swift) | Preview one question in two workspaces. A private topic, disabled card or missing subject cannot silently become a personal claim. |
| Get agreement | [Audio setup](../Sources/Cue/AudioSetup.swift), [capture](../Sources/CueCore/Audio.swift) | Changing the voice inputs or engine resets consent. An unavailable single-app selection cannot silently expand to all applications. |
| Separate voices | [Apple speech and WebSocket input](../Sources/CueCore/Audio.swift), [utterance assembly](../Sources/CueCore/StreamingTurns.swift) | A final provider segment can still be mid-question. Detect the boundary and label a speaker change. An unidentified call is a mix. |
| Find proof | [Read-only sources](../Sources/CueCore/Sources.swift), [commit credit](../Sources/CueCore/CommitFeed.swift), [visible text](../Sources/Cue/WindowText.swift) | The cited line opens at the exact revision. A matching login proves authorship only. A stale or filtered source is insufficient. |
| Form an answer | [Evidence rules](../Sources/CueCore/Grounding.swift), [conversation](../Sources/CueCore/Meeting.swift) | Resolve the actual action and subject. A disputed number, role, deployment environment or date changes the output into a question. |
| Keep the reply readable | [Answer view](../Sources/Cue/Reading.swift), [window controller](../Sources/Cue/Entry.swift) | Leave keyboard focus alone. Keep one suggestion in view, surface changes immediately and show prior evidence only when still allowed. |
| Check sharing | [Presentation](../Sources/Cue/Presenter.swift), [synthetic slide](../Sources/Cue/ShareProbe.swift), [receiver](../Sources/CueCore/Receiver.swift) | Require a readable control, visible slide, no cue text and a clear center in sampled frames. Verify the actual receiving app independently. |
| Finish | [Session controls](../Sources/Cue/Desk.swift) | Stop new input and cancel pending work. Clear working data independently from profiles and credentials. |

### What makes an answer personal

A saved workspace is explicit, scoped memory. The user can rehearse an introduction, vocabulary, current priorities, working style, education, tools and examples of their own work. An alias changes retrieval while the quote remains intact. An answer card can have several prompts, a natural reply and a shorter alternative. An import produces a reviewable draft. Cue must not copy a résumé bullet into a first-person sentence without knowing who did the work.

**Evidence takes priority over eloquence.** A general model can sound fluent while repeating a superseded date. Cue’s optional providers receive a bounded evidence selection task. They cannot publish prose to the reading surface. This protects against one observed failure of the system-model baseline. It limits the range of questions Cue can answer from unstructured material. Profile authoring and manual correction are part of the product.

### What counts as a fair comparison

[Cluely’s Live Insights guide](https://docs.cluely.com/feature/liveinsights) describes session controls, typed requests, custom modes and suggestions from the transcript. Its [pricing page](https://cluely.com/pricing) distinguishes ordinary meeting features and additional sharing features. Compare a specific version and plan. A vendor statement or a local preview cannot establish what another person saw.

NexQ has separate decisions for [detecting a question](https://github.com/naxhq/NexQ/blob/c756e9f796adffd3b4f5154049877b80e618836a/src-tauri/src/intelligence/question_detector.rs) and [acting on early turns](https://github.com/naxhq/NexQ/blob/c756e9f796adffd3b4f5154049877b80e618836a/src/lib/autoAnswer.ts). Measure both. Report errors on each project’s examples before and after tuning. Do not convert a count of internal decisions into claims about distraction or bills.

For native assistance, compare the system recognizer independently from the system language model. Include both a continuing chat and a fresh prompt at each state. A compact prompt and a correct source line can still produce an incorrect reply. Report the model’s actual response and its delay. For the app, a digital frame with the complete supported sentence is the earliest measurable candidate for a usable reply. Only the person speaking can rate its naturalness.

### What blocks expansion

- Before advertising a new language, repeat transcription, intent, negation, correction and attribution checks in that language.
- Before labeling a new capture mode as supported, observe the actual receiver and recording across app and OS versions. Track failures on display switches and expired permissions.
- Before enabling a new provider, verify real sample output, cancellation, bounded responses, outage handling, billing disclosure and the destination of shared data.
- Before adding automatic memory, require a review surface, workspace boundaries, expiration, reliable deletion and a way to explain why a past event was retrieved.
- Before advertising performance superiority, collect consented comparisons on unseen questions with identical evidence, audio and a blinded human review. Keep missing, wrong and slow answers in the denominator.

## Acceptance matrix

| Dimension | Required trial | Report |
| --- | --- | --- |
| Grounding | Independent questions on unfamiliar topics, dropped negatives, time conflicts, stale revisions, missing evidence | Exact supported clauses, unsupported claims, abstentions, recoveries and sample counts |
| Personalization | Two workspaces with different answers to the same question, blocked terms, team-only releases, approved wording | Correct speaker and project, exact wording, leak count, personal vs team confusion |
| Comprehension | Blinded readers read the response aloud once before opening proof | Time to understand, edit rate, naturalness, excessive qualification |
| Latency | Event timestamps from end of speech through ASR final, decision, render and usable line | Median and p95 per stage, sample size, timeouts, hardware and load |
| Distraction | Duplicate endings, false starts, overlap, pause, rapid question switch | Unwanted changes, focus changes, obscured text, lost questions |
| Reliability | Ninety-minute calls with noise, route changes, sleep, service outage and exhausted quota | Coverage, dropped frames, recoveries, memory, CPU, energy, failures |
| Sharing | Each app, OS version, window, display, second monitor and recording | Receiver version, positive control, readable slide, leaked text or pixels, unsupported modes |
| Cost | No key, local speech, two streamed channels and ranked requests | Provider minutes, requests, bill or documented estimate, accepted answer denominator |
| Install | Fresh checkout and extracted app, new account and no keys | First successful rehearsal, signing status, permission prompts, deletion and reinstall |

### Release standard

The local demonstration, privacy tests and correction trace must pass on the exact source revision. The ZIP must match its checksum and launch after extraction. Record the platform, revision and known limitations with every claim. Promote a speed or quality comparison only after a controlled run against the named baseline. Receiver proof does not transfer from one product or capture mode to another.
