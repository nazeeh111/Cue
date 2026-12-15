# Cue

Cue is a meeting copilot for Apple silicon Macs running macOS 26 or later. It gives you one short answer to say aloud. Open **Sources** on the suggestion to see the exact turn, note line, or GitHub revision behind it.

This is an early English-language build. Cue recognizes explicit statements about work, decisions and releases. It can miss unfamiliar wording or misheard speech. Check the source before speaking.

## Try the correction

Choose **Meeting → Rehearse**. The example uses an invented transcript. No microphone, account or service is needed.

| What changes | What you can say |
| --- | --- |
| A question arrives | I built the search index. The team shipped search on Friday. |
| The release note is revised | I built the search index. The team plans to ship search on Monday. |
| A caller disagrees | Can we confirm whether this is live or still planned? |

The correction links back to the microphone turn and line 3 of the revised example. Click the source count to compare the previous wording. The rehearsal advances automatically. You can also advance it yourself.

## Use it in a call

1. Set your name in **Connections** before loading sources. The default name in the example is Nazeeh.
2. Under **Sources**, select a Markdown note or enter a GitHub repository and Markdown path. A blank SHA follows the latest change to the file. A full SHA pins one revision.
3. In **Meeting**, pick microphone, system audio or both. Install the English speech model if prompted. Headphones reduce echo. System audio can include other applications.
4. Explain the inputs, retention and any sharing. Confirm everyone's agreement before pressing **Start listening**. A window snapshot requires separate confirmation.
5. Use **Clear session** to stop and remove the conversation and selected documents from memory. Original files stay in place. Remove saved credentials in **Connections**.

| Action | Shortcut |
| --- | --- |
| Suggest from the last question | ⌃⌥⌘ Return |
| Pause capture | ⌃⌥⌘ P |
| Hide or show all Cue windows | ⌃⌥⌘ H |
| Dismiss the answer | ⌃⌥⌘ D |

**Sharing a display or making a recording?** Hide Cue first and check the receiver. Hiding alone continues capture. Use Pause to stop listening. A full desktop, a camera pointed at your display and third-party recorders can expose visible windows. No claim of universal exclusion.

## Data and accounts

Local rules and on-device Apple speech require no provider key. Deepgram streaming sends raw selected audio to Deepgram. External evidence ranking requires verification and a separate opt-in. A ranker can select an excerpt and cannot insert prose into the answer. Cloud services can charge for usage and retain their own records. See [data handling](docs/privacy.md).

## Build and test

Use Xcode 26 or newer with Swift 6.2 or later. There are no Swift package dependencies.

```sh
swift test -j 2
swift run cue-check
swift run cue-check --soak 90
./scripts/package.sh
```

The build script writes a local app and ZIP under `.artifacts/latest`. The default build is ad-hoc signed. It has no Developer ID or notarization. See [compatibility checks](docs/testing.md) for synthetic audio, model availability and verification limits.

[MIT license](LICENSE)
