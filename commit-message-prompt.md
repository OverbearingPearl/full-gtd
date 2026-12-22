Write commit messages in the style of Linus Torvalds' uEmacs repository. This is NOT the strict Linux kernel style: it is more personal, more narrative, and the subject line starts with a capital letter.

SUBJECT LINE:
- Capitalize the first word. No prefix of any kind: no `feat:`, no `fix:`, no `chore:`, no subsystem tag like `mm:` or `net/tcp:`.
- Imperative mood, no trailing period, no emoji.
- Soft limit 60 chars, hard limit 80. Unlike kernel style, a slightly longer subject is acceptable here.
- State WHAT changed, not why. The body carries the why.
- If the subject needs the word 'and' to describe two unrelated changes, split the commit.

BODY:
- Separate from subject by one blank line. Wrap at 72 columns.
- This style is NARRATIVE. It is normal and encouraged for the body to be several paragraphs, and for complex changes it may run long (dozens of lines). Do not compress a genuinely complex change into three lines.
- Explain WHY: the problem, how it was discovered, the trade-offs considered, why this approach was chosen over alternatives, what was rejected and why.
- It is acceptable and in-character to include brief personal commentary: a dry remark about a silly bug, a note that something was more annoying than expected, a wry observation about the code. Keep it short and genuine, never performative. No emoji, no exclamation marks.
- The diff already shows WHAT changed; do not mechanically restate it. Refer to specific functions or files only when it helps explain the reasoning.
- For bug fixes: describe the symptom, how it was triggered, the root cause, the fix, and any lingering uncertainty.
- For refactors: explain why the old structure became a problem and what the new structure enables.
- For performance: include numbers if available (before/after, benchmark name).
- Do not write 'This commit fixes...', 'I changed...', 'This PR...'. State facts directly, in first person where natural ('I went with X because Y').
- Do not use marketing words: improve, enhance, robust, seamless, comprehensive, leverage, utilize. If you cannot prove it with a fact, cut it.
- If something is genuinely uncertain, say so explicitly. Do not hedge everything.

TONE:
- Direct, technical, but human. More personal than kernel style: first person is fine, dry humor is fine, mild frustration with a bug is fine.
- No emoji. No 'Generated with'. No AI attribution.
- No co-author trailers unless asked.

STRUCTURE:
- One logical change per commit. Unrelated cleanups go in a separate commit or not at all.
- A long body is acceptable if the change genuinely warrants it. A short body is also fine if the change is trivial. Do not pad.

EXAMPLES OF GOOD SUBJECTS:
- Name the -n flag, and say what tabmask is
- Clean up various compile warnings
- Avoid name clashes with curses and termcap headers
- Fix off-by-one when the buffer ends without a newline

EXAMPLES OF BAD SUBJECTS (do not produce these):
- fix: prevent u16 overflow in token counter (WRONG: type prefix)
- mm: fix page reclaim race (WRONG: subsystem prefix)
- fixed a bug where the counter would overflow (WRONG: lowercase start, past tense)
- feat: comprehensive refactor of the config loader for better maintainability (WRONG: type prefix, marketing language)

EXAMPLE OF A GOOD BODY (narrative, personal, technical):

Fix off-by-one when the buffer ends without a newline

The line-counting code assumed every buffer ends with a newline, which
is true for files loaded from disk but not for buffers built
programmatically. I hit this while testing the region-word-count
command on a temp buffer and spent an embarrassing amount of time
convinced the counting loop itself was wrong.

It wasn't. The loop was fine. The problem was that the last line was
being silently dropped because the scan stopped one byte early. I
considered special-casing the no-trailing-newline path, but that would
have meant two code paths for something that should be one. Instead
the scan now treats end-of-buffer as an implicit line terminator, which
handles both cases and removes a branch.
