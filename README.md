# Cue

A meeting copilot for Apple silicon Macs. Cue puts a sentence you can say next to your call. Expand it when you need more detail. Click the book to see who said it, which line changed, or exactly what a GitHub commit supports.

[Download Cue 0.2.0](https://github.com/nazeeh111/Cue/releases/download/v0.2.0/Cue-0.2.0-arm64.zip) · [SHA-256](https://github.com/nazeeh111/Cue/releases/download/v0.2.0/Cue-0.2.0-arm64.zip.sha256) · [Measurements](docs/measurements.md) · [Product specification](docs/product.md) · [Privacy](docs/privacy.md)

**Early English-language release for macOS 26 and later.** Local answers use evidence rules and wording you approve. Cue can miss unfamiliar phrasing, speaker changes or misheard negatives. Follow the evidence before relying on a suggestion.

![Cue’s meeting view with the local practice call, active inputs, question field and Start meeting button](docs/meeting.png)

## Install from Finder

1. Download and unzip the Apple silicon archive. Drag **Cue** to Applications and open it.
2. This community build is ad-hoc signed. It has no Developer ID signature or Apple notarization. If macOS cannot verify the developer, review [Apple’s instructions](https://support.apple.com/en-us/102445). Only if you trust the download and your Mac permits it, use **System Settings → Privacy & Security → Open Anyway**. Keep normal security settings in place.
3. Click **Try a live correction** in **Meeting**. No account, permission or service is needed. Select **Voices off** to turn on synthetic speech for the sample.

## Watch an answer change

The sample runs automatically. Jump between **Answer**, **Revision** and **Conflict** to inspect each step. Choose **Float answer** to try the compact overlay. The book opens the original words.

| When the caller asks what you built and what shipped | Cue suggests |
| --- | --- |
| The microphone identifies your work and the [original note](https://github.com/nazeeh111/Cue/blob/0be9081d39e200cad96ff3de3276d76673e0c525/Examples/Rollout.md#L3) says Friday | I built the search index. The team shipped search on Friday. |
| The [same line changes](https://github.com/nazeeh111/Cue/blob/9aa0556322fcfe1cd8f9b8d0e12863445ed3a522/Examples/Rollout.md#L3) | I built the search index. The team plans to ship search on Monday. |
| Another caller says it already shipped | Can we confirm whether this is live or still planned? |

![The corrected team statement on a separate line, with two current sources and the superseded Friday note](docs/correction.png)

These are invented examples. The built-in sample uses local revisions. The compatibility suite also retrieves the two linked GitHub commits and tests the change against a freshly read Markdown file.

## Keep talking when they ask for more

Press **⌃⌥⌘R** to open a scrollable reader. Change the text size without switching apps. Cue holds the current question while you read. A correction can still replace an obsolete answer. If sources disagree, read the conflicting statements before asking for clarification.

Write up to four extra lines under **My profile → Answers → If they ask for more**. For a source-based reply, Cue can show up to three related facts with their supporting passages in the book. The compact view keeps the names of files and revisions out of the way. [Try the reader and review the criteria](docs/reading.md).

## Make it sound like you

Open **My profile** before attaching sources. Use a workspace per role or client. Add your role, introduction and current priorities. In **My work**, write one fact per line, starting with “I” for your contributions and “The team” for shared work. You can also import an approved text document, Markdown file or text-based résumé PDF for review.

Use **Review wording** to check how Cue reads your facts. In **Answers**, add a likely question, alternative phrasings separated by `|`, a response you would actually say, and an optional short version. Use **Boundaries** for excluded topics and aliases such as `Compass = Search`. Try a question in **Preview**. If the answer is missing, choose **Write my answer**. Search your saved wording in **Answers**. Choose **Use for now** for an in-memory profile, or turn on **Remember on this Mac** to save an encrypted copy. [Walk through a fictional workspace](docs/personalization.md).

## Start a call

- **Sources** reads selected Obsidian Markdown files, GitHub Markdown revisions or commit titles. Look up a public GitHub username, paste a commit or Markdown permalink, or choose several notes at once. Enter a full SHA to pin a revision or leave it blank to follow changes. Commit credit requires an exact GitHub login match. A commit alone cannot establish a release.
- **Meeting → Audio & timing** lets you choose the microphone, system audio or both, optionally limit system audio to one app, select a time limit and set how long turns stay in memory. Install the English speech model if prompted. Use headphones to reduce echo.
- Explain the selected inputs, retention and any provider sharing. Choose **Start meeting**, review the inputs, confirm everyone agrees and select **Start listening**. Each optional window snapshot needs separate approval.
- **Conversation** lets you search by speaker or words, inspect overlaps and correct a turn. Changing a speaker or a word rechecks the answer and the overlap markers. Apple speech separates the microphone from the call mix. Deepgram can supply speaker labels within the remote mix.
- **Clear session** stops capture and drops the session. Saved profiles and Keychain credentials have separate deletion controls.

## Keep Cue off a shared screen

**For a full desktop or an unknown recorder, press ⌃⌥⌘L before sharing.** Share lock hides Cue’s private windows and blocks reopening until you unlock from the menu bar. It leaves listening active. Use Pause to stop capture.

To keep reading Cue, share only your slides or a single application window. For a multi-app demo, **Sharing → Several apps → Create presentation window** creates a silent local feed configured to exclude Cue. In [Zoom](https://support.zoom.com/hc/en/article?id=zm_kb&sysparm_article=KB0060596), select only the **Presentation** window. Other apps and notifications on that display may appear. Test the actual receiver and its recording first.

**Sharing → One window → Run local check** tests an image and a silent recording. **Several apps → Check Presentation** runs the slide through the Presentation renderer. **Show practice slide** lets you check your meeting app from another device. The compatibility suite checks ScreenCaptureKit and sends the test frames through a separate WebRTC receiver. Zoom, Meet, Teams, full-display recording and external capture devices remain unverified. See [sharing checks and limits](docs/testing.md#screen-sharing).

## In the moment

<img src="docs/overlay.png" alt="Compact floating correction with its evidence link, pin, pause, hide and dismiss controls" width="424">

Use the menu bar or hold **Control + Option + Command** with one key below. Click **Shortcuts** in the sidebar for the full list. Hover over the suggestion, pin it or open its evidence to hold it while you read. A factual correction can still replace an obsolete answer.

| Key | Action | Key | Action |
| --- | --- | --- | --- |
| Return | Suggest from the last question | E | Toggle evidence |
| B | Catch up | N | Next step |
| F | Ask back | D | Dismiss |
| P | Pause capture | H | Hide or show Cue |
| L | Lock for sharing | R | Expand or collapse |

## Optional services

Local rules and Apple speech need no provider key. **Connections** can verify an installed Apple Intelligence model, an authenticated Codex CLI, an explicitly chosen Ollama model or an OpenAI API model using a synthetic question. A verified model can highlight related evidence. Choose **Search my saved questions** to let the model suggest a matching answer when Cue misses a paraphrase. This shares the current question and up to six saved prompts. Your responses stay on your Mac and you review the match. Model-written claims never enter the spoken answer. Deepgram is a separate opt-in that sends selected raw audio. Account limits and fees may apply. [Review what leaves the Mac](docs/privacy.md).

## Build and test

Use Xcode 26 or newer with Swift 6.2 or later. The app has no third-party Swift package dependencies.

```sh
swift test -j 2
swift run cue-check
swift run cue-check --soak 90
./scripts/package.sh
```

The package is written under `.artifacts/latest`. [Reproduce the speech, provider, desktop and receiver tests](docs/testing.md). Report problems with synthetic examples only.

[MIT license](LICENSE)
