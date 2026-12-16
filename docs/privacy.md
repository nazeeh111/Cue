# What Cue can see and send

**Start with consent.** Explain who will be heard, what will be shared, the services selected and when text will disappear. Confirm everyone agrees. Revisit the agreement when people join or the inputs change. Pause if anyone withdraws consent. Rehearsal uses invented text and optional synthetic voices.

## Inputs and destinations

| Input | Scope | Control |
| --- | --- | --- |
| Microphone | Identified as You. Other voices in the room can be misattributed. | Select before starting. Use headphones to reduce echo. |
| System audio | Includes other apps and notifications by default. The single-app filter requests audio from a chosen running process. No screen output is registered on the audio stream. | Select a call app under Audio & timing. Check the result with synthetic speech. Browsers can include other tabs. Audio from helper processes may be missing. Reselect if the app exits. |
| Apple speech | Local English model. A missing asset may require an explicit download from Apple. | Install from Meeting. No automatic cloud fallback. |
| Deepgram | Selected raw audio sent over separate encrypted WebSocket streams. Only the remote channel requests speaker labels, which are estimates. | Save a key, select the engine, approve sending audio, then confirm consent. Stop with Pause. |
| Window text | One user-selected window, one local OCR pass. Text expires after a minute. | Approve each read separately. Forget it earlier in Sources. Screen excerpts stay out of model ranking. |
| Presentation | A separate silent video surface requests display content with Cue excluded. Other applications and notifications may appear. | Confirm before creating it. Select only the Presentation window in the meeting app. Stop from Cue or the menu bar. |
| Local sharing check | Cue opens two synthetic windows and creates temporary images and a short silent movie of its own windows. | Start or cancel explicitly. The test directory is removed on normal completion or cancellation. A forced quit may leave synthetic test files in temporary storage. |
| Selected Markdown | Reads only selected Obsidian notes or Markdown files. Select up to eight together. No vault scan. | Refresh, Forget or Clear session. Source files are never edited. |
| Selected GitHub content | GET requests to the GitHub API for a chosen repository, file path or commit metadata. No write operation. | Choose public access or explicitly enable a saved read-only token. A blank revision follows new changes. |
| Personal profile | In-memory draft, active workspace, optional encrypted local copy. | Review imported text, choose whether to save, detach or delete. Evidence ranking excludes profile passages. Optional question matching shares selected prompts. |

Looking up a public GitHub handle queries GitHub for recent public repositories without a token. Loading selected content is a separate request. Listing installed Ollama models queries the loopback service. Check where that service actually runs inference.

**Search my saved questions** is a separate opt-in. When you request a match, Cue sends the caller’s question and up to six eligible prompt fields, including alternate phrasings, to the verified model. Leave it off for sensitive prompts. Cue keeps the stored replies and extended answers out of that request. A match requires your approval before Cue shows your wording as the answer.

The default suggestion engine works locally. It uses explicit English statements and approved responses. Optional model ranking highlights a related passage in the evidence view. It cannot change the spoken line.

Cue sets the [Deepgram model improvement opt-out](https://developers.deepgram.com/trust-security/your-data) on both channels. Usage and request metadata can remain at the provider. The flag can affect pricing. Cue waits for a completed utterance or a tagged speaker change before offering an answer from the stream.

**Connections** verifies a selected model with a synthetic request. This request may consume a quota. Apple Intelligence uses the system model. Ollama uses an existing endpoint on `127.0.0.1:11434`. Verify how that model is served. A local endpoint can still forward data. The OpenAI API uses a separately configured key and chat model. An optional Codex route runs a trusted, user-selected CLI, checks sign-in and uses ephemeral, read-only execution from a temporary directory. ChatGPT sign-in and API billing are separate. Cue never reads a Codex login file or browser session.

External ranking needs a separate opt-in. Each request contains the question and up to six filtered, topic-related excerpts, without file paths or location metadata added to the prompt. The prompt can contain personal details you selected or spoke. The budget is 25 ranking requests for an authorization. Verification requests are separate. Provider choice, pause and session clearing affect authorization. Private profile and screen answers skip ranking. A remote service has its own retention practices. Clearing local text cannot recall data already sent.

## Source hygiene

Select only material you have permission to use. Cue checks for common credentials, email addresses, URLs, long token-like values and certain instructions. For Markdown, it skips initial front matter, code fences, headings, quoted blocks, HTML comments and blocks delimited by `[[private]]` and `[[/private]]` on their own lines. This filtering is heuristic. It can miss sensitive words, especially across lines or turns. **Raw audio cannot be screened for secrets before streaming.** Keep sensitive calls on approved infrastructure or leave capture off.

Auto-refresh checks notes every five seconds while active and visible. Pinned GitHub revisions remain fixed. Signed-in checks run once per minute. Public checks share a nominal 48 metadata requests per hour across moving selections. Extra downloads and other clients may consume the remaining [GitHub quota](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api). Use Refresh to check earlier or retry after an access or quota failure. Disable it in Sources. On failure, the affected source leaves the answer and the status explains what went wrong. GitHub read-only tokens should be fine-grained and restricted to Contents read access for the repositories you select. The app never requests a write scope. Removing a key in Cue does not revoke it with its issuer.

## What remains

- **Hide** removes the windows. **Share lock** also prevents reopening through the Dock and shortcuts until explicit unlock from the menu bar. Both stop the presentation. Listening continues. The status menu remains visible.
- **Pause** stops capture, pending ranking, presentation, window reads and automatic refresh. It retains recent turns and sources for review. Starting capture again requires fresh consent.
- **Correct** can change a speaker or transcription. **Forget turn** removes a turn and dismisses its answer. **Forget** drops a selected source. **Clear session** stops capture, clears the session, removes its selected sources and discards unsaved profile changes.
- The rolling transcript retains at most 600 final turns, subject to the selected 5–120 minute retention window. Partial speech expires in ten seconds. An answer expires after at most 90 seconds. Documents remain in memory until forgotten, cleared or quit. Cue does not write meeting audio, snapshots or meeting history to disk.
- Saved profiles use AES-GCM with a random key in the local Keychain. The encrypted file is `~/Library/Application Support/io.github.nazeeh111.Cue/profiles.cue`. Use **My profile → Delete saved profile**. Remove account keys separately under **Connections**. Operating system backups, memory management, other applications and cloud providers have their own behavior.

## Screen sharing

[Apple’s legacy window sharing setting](https://developer.apple.com/documentation/appkit/nswindow/sharingtype-swift.enum/none) cannot guarantee that other capture tools omit an overlay. Share only one known window and inspect the receiver. For full-display sharing or an unknown recording mode, enable Share lock before starting. Menus, the Dock, system indicators and physical camera images may still be visible. [Run the synthetic compatibility check](testing.md#screen-sharing).
