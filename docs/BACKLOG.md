# Backlog

Known issues and improvements that were reviewed and deliberately left for
later. None of them puts written notes at risk. Items are grouped by area,
most useful first.

## Usability

- The tag sheet still saves each tick at once and leaves the selection on,
  as the album sheet did before it got a "Done" button.

## Performance and battery

- Every non-forced backup run (after each change and at app start) reads
  and hashes every note to decide whether anything is pending. Fine for
  hundreds of notes; a cached size and modification time per file would
  avoid it.
- Search scans all note text on each keystroke, and timeline grouping is
  recomputed while the timeline is hidden. Fine for hundreds of notes.
- The editor restyles the whole note on each keystroke (O(n) for very long
  notes). The note preview runs a regex over a whole line, which is slow
  for a huge single-line note.
- If libsodium cannot be loaded, Argon2id silently falls back to pure Dart
  (about 10x slower).

## Backup

- Run lock edge cases: the holder refreshes the lock every 30 s and a
  lock not refreshed for 2 minutes is taken over (a stopped WorkManager
  job also releases it), so a lock left by a dead isolate, or an empty
  lock file (disk full), delays backups by up to 2 minutes. Two runs
  taking over the same stale lock at once can both run. A run whose
  isolate stalls for over 2 minutes (CPU asleep, app frozen) loses its
  lock; it checks ownership before every upload and state save and stops
  when it was taken over, but one upload already in flight at that moment
  still completes and can overwrite a newer copy uploaded by the run that
  took over; the server keeps that older copy until the note changes
  again. `releaseHeld` on a stopped
  job also deletes the lock slightly before the engine is destroyed, so a
  new run can start while the last write of the stopped one finishes.
- The folder name is compared as typed, so `nikki` and `nikki/` count as
  different destinations (one redundant full upload).
- When the background job pins a first-seen host key it saves its own copy
  of the server settings, which can overwrite a Settings save made at the
  same moment.
- `restoreNotes` is not serialized with `runBackup` (last write wins on the
  state file; at worst redundant uploads).
- The remote replace is remove-then-rename, so a remote file can be missing
  until the next run if the connection drops in between.
- `ensureLayout` creates only the last folder level.
- `SSHDisconnectError` is reported as "other" rather than "network".
- The SFTP integration test leaves a `nikki-test-<ms>` folder on the server.

## Vault and lock

- The "Finish restoring" prompt reappears at every cold start until the
  user taps "Not now"; it cannot be dismissed for good if the original
  server is gone.
- If the app is killed on the recovery-phrase step of first setup, the
  3-word confirmation is skipped (the vault already exists).
- The failure counter is written after the PIN is checked; pre-incrementing
  it would make an attempt that fails to save its count not free.
- A clock moved backwards can leave a lockout far in the future (cap it at
  now + the current lockout).
- An active lockout is not shown when the lock screen opens, and a PIN typed
  during a lockout is reported as "wrong PIN".
- Change PIN checks the current PIN last.
- `vault.json`: no typed error for a missing or corrupt file, the version
  and stored KDF values are not validated.
- Restore writes the device secret before `vault.json` (small crash window).
- Wiping secrets from memory is best effort (Dart strings and isolate
  buffers cannot be zeroed).
- Auto-lock set to "Immediately" locks the diary while the system Save-as
  dialog of the export is open; the file is still saved, but the user
  returns to the lock screen.
- The upgrade of PIN key parameters on unlock ignores failures silently; a
  debug-only log of the exception type would help diagnose a device that
  never upgrades.

## Localization

- A status or error message already on screen in Settings stays in the
  previous language after switching language until the next action.

## Editor

- `***x***` is styled imperfectly; inline toggles can wrap across newlines.
- A blank line inside a multi-line selection breaks list-prefix removal.
- A line like `1984. ` is treated as a numbered list item.
- A new note's creation time is taken when the editor opens, not at the
  first save.

## Build

- If `android/key.properties` exists but lacks a value, Gradle fails with an
  unclear error; the "no key.properties" warning prints on every build.

## Verify on a device

- WorkManager behaviour of the per-change backup job has only been tested
  in unit tests: `onTaskStopped` releasing the run lock, the replace policy
  cancelling a running job, and retries after a network failure or a
  skipped run. Check with airplane mode: edit a note, close the app, turn
  the network back on, and confirm the last-backup time updates.
- Confirm directly that Argon2id runs natively on the device (not the pure
  Dart fallback). The 1.0 to 1.1 update was checked on a Pixel 9a (unlock,
  notes, export, backup), but nothing on screen shows which path ran.

## Tests

- Add known-answer vectors for Argon2id and XChaCha20-Poly1305 (HKDF has
  one), so a library upgrade cannot silently change the vault format.
- "a note deleted during its on-save embedding is not resurrected"
  (`ai_service_test.dart`) can fail on a busy machine: `AiService.idle()`
  does not wait for the index removal that `onNoteDeleted` starts.
- Missing tests: grace-0 quick return in auto-lock, failure paths of
  `markUnlocked` on the recover and setup screens, the calendar test skips
  the 1st of the month, editor lifecycle save.
