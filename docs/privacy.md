# How Cue handles a session

**Start with consent.** Explain who will be heard, what may be shared, the cloud services selected and when the text goes away. Obtain everyone's agreement, including new participants. Pause if anyone withdraws consent. Rehearsal uses invented text.

| Input | Default behavior | Control |
| --- | --- | --- |
| Microphone | Your own channel, identified as You | Select or deselect before starting |
| System audio | Other apps on this Mac, including notifications | Choose before starting. Use headphones. |
| Apple speech | On-device English model, separately downloaded if missing | No automatic switch to a cloud provider |
| Deepgram | Off. Enabling it sends raw selected audio over WebSocket | Set a key, select it, approve sending and confirm consent |
| Window context | Off. One chosen window passes through local OCR | Affirm consent for each snapshot. Text expires after one minute. |
| Obsidian | One Markdown file you select | Read-only. No vault traversal. Forget or clear at any time. |
| GitHub | Selected Markdown path. GETs to api.github.com | Optional read-only Contents credential. Refresh checks a commit, then fetches that exact version. |
| Ranking | Off. Local rules work independently. | Verify a provider with a synthetic question before enabling. |

On-device ranking uses Apple's system model. Ollama uses the existing local service on 127.0.0.1 port 11434. Verify your chosen model is local. Codex uses a user-selected CLI, a login check and an ephemeral, read-only invocation in a temporary directory. Only use a trusted installation. ChatGPT or Codex access is separate from OpenAI API billing. Cue never imports a browser session or reads a Codex login file.

An external ranker receives a question and up to six filtered excerpts. Screen text is excluded from ranking candidates. The identity of a selected file and the display location are omitted from the ranking prompt. Raw audio sent for transcription cannot be screened for secrets first. Cue skips many recognizable credentials, long token-like strings, URLs, email addresses and certain instructions. It skips fenced code, initial front matter and marked private blocks in Markdown. Filtering is heuristic. Never select secrets, restricted sources or calls where the chosen provider is prohibited.

Keep the text window small. Cue keeps at most 600 final turns in memory and applies the selected retention duration. Answers expire after at most 90 seconds. Selected documents stay in memory until forgotten, cleared or quit. Cue does not intentionally store audio, images or a meeting history on disk. macOS and external services have their own behavior. Clearing cannot recall data already transmitted.

The system Keychain holds keys you explicitly save. Use a fine-grained GitHub token limited to read-only Contents for specific repositories if needed. Deleting a saved credential in Cue does not revoke it with the issuer.

**Do not trust blanket invisibility claims.** [Apple documents the legacy window sharing constant](https://developer.apple.com/documentation/appkit/nswindow/sharingtype-swift.enum/none). Use Hide before sharing a whole display, or share a separate application window and inspect the received result. Menus, the Dock and recording indicators may remain visible.
