# Cue 0.2 · Reading, personal context and sharing

A caller asks a question while you are still listening. Cue should give you a sentence you can use immediately. You choose when to see a longer explanation, check the original words or ask for clarification.

## A practical comparison

[Cluely Live Insights](https://docs.cluely.com/feature/liveinsights) describes fast prompts, keyboard requests and different meeting modes. [NexQ](https://github.com/naxhq/NexQ) describes separate voices, workspaces, provider choices and adjustable displays. The [broader survey](product.md#decisions-from-the-field) covers additional approaches. Cue’s design gives the short reply, extended explanation and original evidence different places on screen. The goal is to make each action easy to find without leaving a file path on the reading surface.

## What to try first

1. Choose **Try a live correction**. Open the floating answer. Read the sentence, then open the book to see the revision. Close the book. Press **Control + Option + Command + R** to expand or collapse.
2. End the sample. Open **My profile → Try a fictional example → Answers**. Expand **If they ask for more** on the testing question. You can prepare four additional lines of up to 200 characters each. Select **Use for now** and ask “How do you test a change?” on the Meeting page. Choose **Read more**. Change the size with the two type controls.
3. Use the same flow with your own introduction, role, exclusions and approved answers. A saved profile is optional. **Sources** can also read several selected Markdown notes, a repository’s recent commits and a specific Markdown revision. Select only what belongs in the meeting.
4. Under **Connections**, verify Apple Intelligence, an installed Codex CLI, a selected local Ollama model or an API model. Enable **Search my saved questions** only if those prompts are appropriate for that service. When an unfamiliar phrasing has no direct answer, click **Search my answers**. Check the proposed reply before choosing **Use this answer**. It is fine to leave the original clarification in place.

## Criteria and failure cases

The table is a checklist for review. A row describes the expected result, with the last column identifying the test or remaining uncertainty.

| Criterion | Expected result | How to challenge it |
| --- | --- | --- |
| First glance | One compact sentence or two short clauses. No filename, hash, timestamp or source count in the popup. | The audio lab rejects old example identifiers in OCR. Review a long name and mixed punctuation manually. |
| Density | The compact surface uses 424 × 152 points, down from 424 × 192. The 532 × 330 reader scrolls and supports 17–31 point lead text. | The window test expands, checks focus and restores the original bounds. Test an answer with four long paragraphs. |
| Contrast | The tinted background softens what is behind Cue. The text retains full opacity. Solid mode, high contrast or Reduce Transparency removes the blur. | Test both extremes of backdrop and a visible text sample. A single contrast sample cannot certify every desktop. |
| Stability | Expanding holds the reply. A factual correction can still replace it. Duplicate endings and timestamp edits leave the line alone. | Use the hold, duration and late-turn tests. Repeat with the pointer over the card. |
| Evidence | The book opens the original supporting turn or revision, including the previous version when safe. | Withdraw a source while proof is open. A stale answer or deleted quotation must disappear. |
| More detail | Only approved script lines or recent related contributions and facts can extend a reply. | Introduce a second claimant, a release date, a blocked word and an unrelated project. Check the expanded view again. |
| Authorship | A linked GitHub login supports commit credit. A title cannot establish a production release. | Select the wrong handle, then correct it in a fresh workspace. A remote first-person claim must stay with the caller. |
| GitHub | Find recent public projects by handle. Use a read-only token only for selected content when explicitly enabled. | Try a misleading hostname, embedded credentials, branch link, hidden directory, stale revision and expired quota. |
| Obsidian | Choose Markdown files without crawling the vault. Refresh, forget and clear remain independent controls. | Select too many files, a symlink, a restricted path and a note with private blocks. Check that nothing writes to the vault. |
| Personal relevance | Keep approved wording. Match alternate questions, short versions, exclusions and separate workspaces. | Repeat the same 32 checks across two profiles. Attempt to replace an answer with a different speaker’s work. |
| Model assistance | A verified service may rank evidence or match up to six saved prompts after a separate opt-in. The user approves a match. | Try a failed login, a non-digit reply, a late response, a blocked question or a canceled search. |
| Disclosure | The model receives only the allowed question and candidate text for the task. Answer bodies stay out of prompt matching. | Examine the test payload. Remember that spoken details or facts also present in a separate attached source follow that source’s rules. |
| Audio | Capture starts after consent. Silence and fragments cannot trigger a completed answer. | Compare recognition, overlap timing and conflict handling on identical generated inputs. Physical routing and group diarization require separate trials. |
| Time | Measure end of question to drawn reply separately from source-change to revised line. | Use the audio lab. Include late or missing answers and disclose any prerecorded-event replay. |
| Focus | The panel and evidence stay nonactivating. Common actions need one click or one shortcut. | Keep typing in an editor while showing evidence, expanding, shrinking, hiding and dismissing. |
| Sharing | Keep the tested slide legible through overlap, movement and expansion. Require the receiver to detect an intentionally visible card. | Inspect original movies, the WebRTC receiver and its decoded recording. Challenge the detector with one obstructed frame and a blank frame. |
| Full display | Hide Cue windows and block accidental reopening before an unknown capture. | Lock first. Test the Dock and hotkeys. The menu and capture indicators can remain visible. |
| Cost and limits | Local rules work without an account. External sharing is optional, metered and bounded. | Check your provider’s actual bill, cancellation, 401, 402, 429, 503 and 504 handling and whether a local endpoint forwards requests. |
| Installation | A user can unzip, launch and rehearse without a terminal. | Verify the published checksum and repeat focus, capture and playback on the extracted package. This release has no Apple notarization. |

## Where a test result stops

The WebRTC test uses the two synthetic ScreenCaptureKit window paths and an independent decoder on one machine. A whole-display capture can include private content. **Share lock** removes Cue windows and keeps listening. **Pause** stops capture. For Zoom, Meet, Teams, a new recorder or a different display, check the practice slide on a receiving device and inspect its recording. An unsupported mode never inherits a pass from another mode.

[Previous recognition and language-model trials](measurements.md) · [Repeat the tests](testing.md) · [Data controls](privacy.md)
