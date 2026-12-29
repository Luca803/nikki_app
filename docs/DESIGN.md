# Nikki — Design

Date: 2026-12-07
Status: implemented in 1.1.0. Later changes are described in the README.

## 1. Purpose

Nikki is a private, end-to-end encrypted diary app for Android, built with
Flutter. The user writes notes in basic Markdown, groups them by date, and
opens the app with an app-specific PIN. Encrypted notes are cached locally
and backed up to a user-owned remote storage (initially a Hetzner Storage
Box over SFTP), so they can be restored on a new phone.

The project is meant to become public eventually: code, commits and docs are
in English, and no personal data (servers, credentials, names) lives in the
repository. All such data is entered at runtime in the app.

### Success criteria

- The app cannot be opened without the app PIN; device biometrics and the
  phone's own lock never unlock it.
- Notes are never stored or transmitted in plaintext (on disk or remotely).
- A lost phone does not mean lost notes: with the Storage Box credentials and
  the recovery phrase, all notes can be restored on a new device.
- A forgotten PIN is recoverable with the recovery phrase.
- Writing is simple and intuitive, Google Keep-like, with no length limits.

### Non-goals (for now)

- iOS, desktop and web builds (the architecture must not prevent a later
  Linux desktop build).
- Attachments and images: text only.
- Real-time multi-device sync. The remote is a backup, not a collaboration
  hub. Restore is the only download path.
- Biometric unlock. Android only exposes "any enrolled fingerprint", which
  does not meet the requirement that only the owner can open the app.
- Play Store distribution (APK sideload first; nothing should block it later).

## 2. Data model

```
Note {
  id:         UUID v4
  title:      String (optional, may be empty)
  body:       String (Markdown, unbounded length)
  entryDate:  Date (calendar day the note is about; user-editable,
              defaults to the creation day)
  createdAt:  DateTime UTC (immutable)
  updatedAt:  DateTime UTC (set on every content or entryDate change)
  deleted:    bool (tombstone, so deletions reach the backup)
}
```

Supported Markdown subset: headings (`#`, `##`), bold, italic,
strikethrough, bullet lists, numbered lists, checkboxes (`- [ ]`, `- [x]`),
and plain paragraphs. Anything else is kept verbatim as text.

Multiple notes per day are allowed. The timeline groups notes by
`entryDate`, newest first; within a day, by `createdAt`.

## 3. Security design

### 3.1 Keys

- **DEK (data encryption key):** random 256-bit key, generated once at
  setup. Encrypts every note.
- **Note encryption:** XChaCha20-Poly1305, random 24-byte nonce per write.
  The plaintext is the JSON-serialised `Note`. Associated data: note id and
  file format version, so files cannot be swapped between ids unnoticed.
- **Recovery phrase:** 24 words (BIP39 English wordlist, 256 bits of
  entropy). `RK = HKDF-SHA256(entropy, info="nikki-recovery")`. Shown
  once at setup and confirmed by asking for 3 random words.
- **PIN key:** `PK = HKDF-SHA256(Argon2id(PIN, saltPin) || deviceSecret,
  info="nikki-pin")`. `deviceSecret` is 32 random bytes kept in
  `flutter_secure_storage` (Android Keystore-backed). Argon2id parameters:
  m=64 MiB (65536 KiB), t=3, p=1, computed natively with libsodium's
  `crypto_pwhash` (pure Dart is only a fallback if libsodium cannot load).
  1.0 used m=19 MiB, t=2, because pure Dart was too slow for more. The
  device secret means a stolen backup cannot be attacked offline through
  the PIN. The parameters are stored with the wrapped key; when they differ
  from the current ones, a correct PIN at unlock re-wraps the same DEK with
  the new parameters and a fresh salt (notes are not re-encrypted). A
  failed upgrade keeps the old `vault.json` and is retried on the next
  unlock.
- **Wrapped keys:**
  - `wrap(DEK, PK)` stored locally only.
  - `wrap(DEK, RK)` stored locally and remotely in `vault.json`.
  - `seal(DEK, recovery entropy)` (phrase wrap), stored locally only, so
    settings can show the phrase again after the PIN is entered.

Because the PIN-wrapped DEK depends on the device secret and never leaves
the device, a short PIN is never exposed to offline brute force from the
backup. The remote copy is protected only by the 256-bit recovery key.

### 3.2 PIN policy

- PIN: at least 6 digits.
- Failed attempts are counted in secure storage. From the 5th consecutive
  failure the delay doubles each time (30 s, 1 min, 2 min, ...,
  max 1 h). A correct PIN resets the counter.
- Changing the PIN re-wraps the DEK only. Notes are not re-encrypted.
- "Forgot PIN": enter the recovery phrase, unwrap the DEK with RK, then set
  a new PIN.

### 3.3 Runtime protections

- The DEK is held only in memory while unlocked and is cleared on lock.
- Auto-lock when the app goes to background. The grace period is
  configurable (default: immediately; options: 30 s, 1 min, 5 min).
- `FLAG_SECURE`: no screenshots, blank preview in the recent-apps view.
- Search runs only in memory over decrypted notes while unlocked. No
  plaintext index is written to disk.

## 4. Local storage

Application support directory:

```
vault.json            format version, KDF params, salts, wrap(DEK,PK), wrap(DEK,RK), phrase wrap
notes/<uuid>.nikki    encrypted note (header: magic, version, nonce; then ciphertext)
organizer.nikki       encrypted favorites and albums (1.2; absent until the first change)
backup_state.json     map uuid -> sha256 of last uploaded ciphertext; last run info
```

`organizer.nikki` holds the favorite note IDs and the albums (name, emoji,
color, note IDs, creation time) plus an `updatedAt`, never note titles or
bodies. Album names are user text, so the file is encrypted like a note:
sealed with the DEK but with its own associated data
(`nikki-organizer:v1`), so a note file cannot stand in for it. It is loaded on unlock after the notes
and cleared on lock. A file that does not decrypt or parse loads as an
empty organizer and is renamed at once to `organizer.nikki.bad`
(overwriting an older one), so it is never uploaded over a good remote
copy. Loading it never makes unlock fail. Each save drops the IDs of
notes that no longer exist or were deleted; a note that is present but
unreadable keeps its heart and albums.

Saving is atomic: write to a temp file, then rename. The editor autosaves
with a debounce of 1 s and also saves on pop and on app pause.

On unlock, all notes are decrypted into an in-memory index. This is fine
for thousands of notes; if it becomes slow, an encrypted index cache can be
added later without changing the formats.

## 5. Backup

### 5.1 Backend abstraction

```dart
abstract class BackupBackend {
  Future<void> testConnection();
  Future<void> ensureLayout();                 // create nikki/ and nikki/notes/
  Future<void> put(String path, Uint8List bytes);  // atomic: upload tmp + rename
  Future<Uint8List> get(String path);
  Future<List<String>> list(String dir);
}
```

The first implementation is `SftpBackend` (package `dartssh2`): host, port
(default 23 for Storage Box SSH), username, password and remote base
directory (default `nikki`). The credentials are stored in
`flutter_secure_storage`. The host key fingerprint is pinned on first
successful connection (TOFU) and shown in settings.

### 5.2 Remote layout

```
<base>/vault.json            format version + recovery-wrapped DEK only
<base>/notes/<uuid>.nikki    same bytes as the local file
<base>/organizer.nikki       same bytes as the local file (1.2)
```

Version 1.1 lists only `notes/`, so it ignores `organizer.nikki`.

### 5.3 Upload

The upload never needs the DEK. It compares the sha256 of each local
ciphertext against `backup_state.json` and uploads only what changed. It
also uploads the remote `vault.json` when it changed. That file is built
from the local vault with the PIN wrap and the device-bound data removed.
`organizer.nikki` follows the same rule: it is uploaded after the notes,
only when its hash changed. With no local file nothing is uploaded and a
remote copy is left alone. While a restore is pending it is not uploaded
at all, so the organizer of this phone cannot replace the backed-up one
before that has been restored.
There is no periodic job; backups follow changes (like Google Keep).
A non-forced run first decides locally whether anything is pending: the
saved destination differs from the one in `backup_state.json`, a local
file (`vault.json`, a note or `organizer.nikki`, the latter skipped while
a restore is pending) has no or another recorded hash, the last
run failed, or nothing was ever backed up. If nothing is pending it ends
with "up to date" without connecting. Without saved settings it ends with
"not configured", also without connecting.

Triggers:

- 10 s after the last local change (debounced), while the app is open
  (non-forced).
- After each change, a one-off `workmanager` job (`nikki.pendingBackup`,
  network connected, 1 minute initial delay, replaces a queued one). It
  runs a non-forced backup, so it costs nothing when the app already
  uploaded the change, and reaches the server when the app was closed or
  offline. It runs even when the app is locked. A network failure, or a
  run skipped because another run held the lock, is retried with
  WorkManager's backoff. A new change replaces the job even while it
  runs; the stopped job releases its run lock, and the lock is
  heartbeated so one left by a dead isolate expires within 2 minutes.
- Saving the server settings and finishing a restore count as a change
  (debounced run plus the queued job).
- On app start, non-forced (connects only if something is pending). Start-up
  also cancels the 15-minute periodic job of earlier versions.
- A manual "Back up now" button: forced, always connects.

Settings show the last successful backup time and the last error. A failed
upload is retried on the next trigger.

### 5.4 Restore

On a fresh install, the welcome screen offers "Restore from backup":

1. Enter the backend credentials, then test the connection.
2. Download `vault.json` and enter the recovery phrase to unwrap the DEK.
3. Choose a new PIN. A new device secret is generated and the local
   PIN wrap created.
4. Download all `notes/*.nikki`, verify that each decrypts, and build
   `backup_state.json` so nothing is re-uploaded.
5. Download `organizer.nikki`. If it decrypts it replaces any local one
   (byte-identical) and its hash is recorded. Only a missing file
   (`notFound`, as in a 1.1 backup) or one that fails to decrypt
   (`DecryptionFailed`) is skipped; any other error fails the restore,
   which can then be resumed like an interrupted download.

Restore requires the recovery phrase. This is a deliberate trade-off: the
backup cannot be brute-forced through a short PIN.

## 6. UI

Dark theme only (Material 3, near-black surfaces, high-contrast text, one
accent color). Navigation uses `go_router`.

| Route | Screen |
|---|---|
| `/welcome` | First run: "Create new diary" / "Restore from backup" |
| `/setup` | Create PIN -> show recovery phrase -> confirm 3 words |
| `/restore` | Backend credentials -> recovery phrase -> new PIN -> progress |
| `/lock` | PIN pad, attempt delay feedback, "Forgot PIN" |
| `/` | Timeline: notes grouped by day with sticky date headers, search, calendar jump, FAB "new note"; toggle to the reading view |
| `/albums` | Albums tab: grid with the Favorites tile, the albums and "New album" |
| `/albums/favorites` | Favorite notes, newest first; selection removes hearts |
| `/albums/:albumId` | Notes of an album; add notes, edit, delete; selection removes notes or hearts them |
| `/stats` | Statistics tab: summary tiles (notes, words, words per note, days written, current and longest streak), heatmap of the last 12 months or an earlier year (tapping a day with notes opens the Diary at that day), notes per month, per weekday and per time of day, curiosities (longest note, first note, largest album, favorites); computed in memory, read-only |
| `/note/:id` | Editor; `?album=<id>` puts a new note in that album |
| `/settings` | Backup credentials and test, back up now and status, change PIN, show recovery phrase (PIN required), auto-lock delay, language, date format, export notes (PIN required), About |

### Editor

A single text field with **live Markdown styling**: headings, bold, italic,
strikethrough and list items render styled as you type. Markdown markers
stay visible but dimmed. Checkboxes render as tappable boxes that toggle
`[ ]`/`[x]`. Above the keyboard, a formatting toolbar offers heading, bold,
italic, bullet list, numbered list and checkbox; it wraps the selection or
toggles the line prefix. Pressing Enter in a list continues the list.
The note header shows the title field, the `entryDate` (tap to change), and
small "created / edited" timestamps. Tapping the date opens a calendar
sheet. The note text is stored exactly as typed (lossless Markdown).

### Language and date format (1.1)

The UI is localized in Italian and English (ARB files, generated
`AppLocalizations`). The setting is "system" (default: the phone's language
if Italian, English otherwise), Italian or English, and applies at once.
The date format is a separate setting, `dd/MM/yyyy` by default, used for
note dates everywhere (headers, editor, calendar sheet). Both settings are
stored in plain preferences, not in the vault.

### Reading view (1.1)

A second mode of the home screen next to the day view: the full text of
every note one after another, oldest first, with a button to reverse the
order. It reads from the in-memory index, like search.

### JSON export (1.1)

Settings > Export notes: a warning that the file is not encrypted, then the
PIN, then the system Save-as dialog. The file is a JSON list with one entry
per note (id, entry date, created and updated times, title, Markdown text);
deleted notes are left out. It is plaintext by design. The temporary file
used to hand the data to the system dialog is deleted afterwards, and any
left over by a crash is deleted at the next app start.

### About (1.1)

The About screen shows the app version, the licence and the author line at
the bottom.

## 7. Code structure

```
lib/
  crypto/    primitives: KDFs (Argon2id via libsodium), AEAD, key wrapping, recovery phrase. No Flutter.
  vault/     setup, unlock, PIN policy, change PIN, recovery; owns the DEK lifecycle
  notes/     Note model, encrypted file format, NoteRepository (local CRUD + index)
  backup/    BackupBackend, SftpBackend, BackupService, background job, restore
  ui/        router, theme, screens, editor (markdown styling controller, toolbar)
  app.dart, main.dart
```

Dependencies (tentative): `cryptography`, `cryptography_flutter`,
`flutter_secure_storage`, `dartssh2`, `workmanager`, `go_router`,
`flutter_riverpod`, `uuid`, `path_provider`, `intl`, `table_calendar`.
A BIP39 wordlist is vendored or taken from a maintained package.

## 8. Error handling

- A corrupt or undecryptable note file is skipped and listed in settings
  ("N notes could not be read"). It is never deleted automatically.
- Write failures surface as a non-blocking banner. The editor keeps its
  in-memory text.
- Backup errors (auth, network, host key mismatch) appear in settings with
  a clear message. A host key mismatch blocks the backup until the user
  confirms.
- A wrong recovery phrase is detected by the AEAD authentication failure
  and reported as "phrase does not match this backup".

## 9. Testing

- `crypto/` and `vault/`: written test-first. Covered cases: round trip,
  wrong PIN, wrong phrase, tampered ciphertext, change PIN, recover with
  the phrase, Argon2 param upgrade.
- `notes/`: repository CRUD, atomic writes, tombstones, grouping by
  `entryDate`.
- `backup/`: `BackupService` against an in-memory fake backend:
  incremental upload, retry, full restore. The SFTP backend gets a manual
  integration check against a real Storage Box.
- Editor: unit tests for the styling and toolbar transforms (pure string
  and selection logic); widget tests for the main flows.

## 10. Repository and release

- GitHub `Luca803/nikki_app`, open source under GPL-3.0-or-later.
- English README: features, security model, build instructions, backup
  setup (generic SFTP / Storage Box sub-account).
- Commits use the GitHub noreply address.
- Application id `io.github.luca803.nikki`. The release is a signed APK.
  The keystore and its passwords stay out of the repository (`key.properties`
  is gitignored).
