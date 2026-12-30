# Nikki

A private, end-to-end encrypted diary for Android, built with Flutter.

Notes are encrypted on the phone before they are saved or backed up. The
app opens only with its own PIN, and an encrypted backup on your own SFTP
server lets you restore everything on a new phone. There is no account,
no analytics and no server run by anyone but you.

The full design is in [`docs/DESIGN.md`](docs/DESIGN.md); known issues
left for later are in [`docs/BACKLOG.md`](docs/BACKLOG.md).

## Install

Nikki is not on Google Play. Install the APK from GitHub:

1. Open the [latest release](https://github.com/Luca803/nikki_app/releases/latest)
   on the phone and download `nikki-<version>.apk`.
2. Open the downloaded file. Android asks to allow installs from the
   browser or file manager you used; allow it for that app only.
3. Confirm the installation. Updates install the same way, over the
   existing app, and keep your notes.

Requires Android 8.0 or later on a 64-bit ARM phone (from 1.4 the APK
contains only `arm64-v8a` native code). Release APKs are signed with this
certificate (SHA-256):

```
ad:a8:42:4d:da:f5:ea:6b:5c:0a:24:f8:3e:f4:2a:f2:38:31:09:c3:91:3e:37:36:37:15:23:fa:c2:3e:e0:88
```

To check a downloaded APK on a computer:
`apksigner verify --print-certs nikki-<version>.apk`. Android itself
refuses an update signed with a different key, so only the first install
needs this check.

**Do not uninstall Nikki to fix an update problem** unless you have a
recent backup and your recovery phrase: uninstalling deletes the diary
from the phone.

You can also build it yourself (see [Building](#building)).

## How it works

1. **First start.** Choose **Create new diary**, pick a PIN of at least 6
   digits and write down the 24-word recovery phrase that Nikki shows once.
   Nikki asks for three of the words to check you have them.
2. **Write.** Notes are Markdown text attached to a day. The home screen
   shows them grouped by day, or, in reading view, every note in full one
   after another.
3. **Lock.** The diary locks when you leave the app (immediately or after a
   delay you choose) and opens again only with the PIN.
4. **Back up (optional).** In **Settings → Backup**, enter an SFTP server
   you control. Nikki uploads only encrypted files after each change.
5. **Restore.** On a new phone choose **Restore from backup**, enter the
   server and the recovery phrase, and choose a new PIN.

Everything is encrypted on the phone with a key that only your PIN (on
this phone) or your recovery phrase can unlock. Details are under
[Security model](#security-model).

## Features

- **Diary timeline.** Notes grouped by day, newest first, with a calendar
  to jump to any day. Several notes per day are fine, and a note's day can
  be changed. A bar at the bottom switches between Diary, Albums and
  Statistics.
- **Flexible search.** Finds notes containing every word typed, in any
  order, ignoring case and accents, and highlights the matches. Filter
  chips narrow the results to favorites, an album, a year or a tag, with
  or without text. Search runs in memory only.
- **Smart search and theme tags (optional).** With smart search on, a
  "By meaning" section below the word matches lists notes about the same
  thing in other words ("argument" also finds "we quarrelled"). Notes
  are tagged with eight themes (work, health, family, personal growth,
  sleep, friendship, love, stress) automatically. Tags appear on the
  notes and in the editor, where you can remove any tag or add others;
  a tag you removed is never put back. You can also create your own tags
  in Settings → My tags and add them to notes by hand, one at a time or
  to a selection. A language model runs on the phone to do this; it is
  off by default and needs a one-time download (see
  [Smart search and privacy](#smart-search-and-privacy)).
- **Favorites.** Tap the heart in a note, or long-press notes in a list to
  select several and heart them at once. The Favorites tile in Albums lists
  them.
- **Albums.** Group notes into albums with a name, an emoji and a color.
  From an album you can add all notes, those of a period, or ones picked
  from a list; or select notes in the Diary and add them to an album. A
  note can be in several albums. Deleting an album or removing a heart
  never touches the notes.
- **Statistics.** Notes, words, days written and writing streaks; a
  calendar heatmap of the last 12 months (or any earlier year) where
  tapping a day opens it in the Diary; notes per month, per weekday and
  per time of day; the most frequent themes and tags; and curiosities such
  as the longest and the first note and the largest album. Computed on the
  phone when shown, never stored or sent.
- **Reading view.** Switch the home screen from the day view to a
  continuous view of every note in full, oldest first, with a button to
  reverse the order.
- **Markdown editor.** Headings, bold, italic, strikethrough, bulleted and
  numbered lists, and checkboxes, styled live as you type. A toolbar above
  the keyboard applies the formatting; Enter continues a list; tapping a
  checkbox toggles it. Notes have no length limit and are stored exactly as
  typed. Changes save automatically.
- **App PIN.** At least 6 digits, separate from the phone's lock screen.
  Repeated wrong PINs are delayed (see below).
- **Recovery phrase.** 24 words shown once at setup and confirmed with three
  random words. It resets a forgotten PIN and restores a backup. It can be
  shown again in Settings after entering the PIN.
- **Auto-lock.** The diary locks when the app goes to the background, either
  immediately or after 30 s, 1 min or 5 min. The grace period runs while
  the app is in the background, so the diary locks even if you never come
  back to it. While it locks (after saving an open note) the screen is
  covered, so a note is never shown on the way to the lock screen.
- **No screenshots.** Screenshots and screen recording are blocked, and the
  recent-apps preview is blank.
- **Encrypted backup over SFTP.** Only changed notes are uploaded, after
  each change (also when the app is closed or the phone was offline) and
  with "Back up now". Favorites, albums and tags are backed up too, in one
  encrypted file. There is no periodic job: an idle phone makes no
  connections.
- **Restore.** On a new phone, connect to the same server, enter the
  recovery phrase and choose a new PIN. Notes, favorites, albums and tags
  come back.
- **Italian and English.** The app follows the phone's language (English
  for any other language) or the one chosen in Settings → Appearance; the
  change applies at once. Dates are written in the app's language.
- **Date format.** `dd/MM/yyyy` by default, selectable in Settings; the
  day of a note can be typed that way or picked on a calendar.
- **JSON export.** Settings > Export notes saves every note as a plaintext
  JSON file after a warning and your PIN (see Limitations). The note menu,
  the album menu and the selection bar export just those notes.
- Dark theme only.

## Smart search and privacy

Smart search and theme tags are off until you turn them on in
**Settings → Smart search and tags**.

- **One download, from this project.** Turning the feature on downloads
  an on-device language model (EmbeddingGemma 2, about 210 MB, Apache-2.0)
  from this project's own GitHub release. The download addresses and the
  SHA-256 of every file are fixed in the app, and a file that does not
  match is deleted. By default it starts only on Wi-Fi. This download is
  the only network request smart search makes, and it sends nothing about
  you or your notes.
- **Your text never leaves the phone.** The model runs on the phone, only
  while the diary is unlocked. When the diary locks, it is stopped and
  the decrypted text and the index are dropped from memory.
- **The index stays on the phone.** What the model computes from your
  notes is saved encrypted with the same key as the notes, in
  `semantic.nikki`. It is never uploaded or backed up; after a restore it
  is rebuilt on the new phone (once the model is downloaded there too).
- **Tags travel in the backup.** Tags are kept with favorites and albums
  in the encrypted `organizer.nikki`, so they are backed up and restored
  like them.
- **It can fail without harm.** If the model is missing, damaged or
  cannot run on the phone, Nikki works exactly as without it: word search
  and unlocking are never affected.
- **Delete model and index** in Settings removes the model files and the
  index; your notes and tags stay.

**Going back below 1.4 is not supported.** Android does not install an
older version over a newer one, so going back means uninstalling and
restoring from the backup. Nikki 1.3 and older cannot read the 1.4 file of
favorites, albums and tags: they restore none of them, and the first
favorite or album change there replaces the backed-up copy, so favorites,
albums and tags are lost for good. Notes are never affected.

## Security model

A summary of section 3 of [`docs/DESIGN.md`](docs/DESIGN.md).

**Keys.**

- A random 256-bit **data key** (DEK) encrypts every note with
  XChaCha20-Poly1305 and a fresh random nonce on every write. The note id is
  bound to the ciphertext as associated data, so encrypted files cannot be
  swapped between notes unnoticed.
- The **PIN key** is derived as
  `HKDF-SHA256(Argon2id(PIN, salt) || deviceSecret)`. Argon2id runs natively
  through libsodium with 64 MiB, 3 iterations, 1 lane. The parameters are
  stored with the vault; a vault made with older ones (1.0 used 19 MiB,
  2 iterations) is re-wrapped with the current ones at the next correct PIN,
  with the same data key, so notes are not re-encrypted. The `deviceSecret`
  is 32 random bytes in Android Keystore-backed secure storage.
- The **recovery key** is derived with HKDF-SHA256 from the 256 bits of
  entropy behind the 24-word recovery phrase (BIP39 English wordlist).
- The DEK is stored only in wrapped form: wrapped with the PIN key (on the
  phone only) and with the recovery key (on the phone and in the backup).
  The phrase itself is kept on the phone sealed with the DEK, so Settings
  can show it again after the PIN.

**What this means.**

- The PIN-wrapped key never leaves the phone and depends on the device
  secret, so the backup cannot be attacked by guessing a short PIN. The
  backup is protected only by the 256-bit recovery key.
- The backup server stores only ciphertext and the recovery-wrapped DEK. It
  never sees note text, titles, the PIN or the phrase.
- The backup server does see some metadata. Each note is one file named
  after its random note id, so the server knows how many notes there are.
  Files are not padded, so a file's size reveals roughly how long the note
  is. File modification times show when each note was last changed, since
  changes are uploaded about 10 s after you stop writing. A deleted note is
  not removed from the server: its file is replaced by a small encrypted
  tombstone (an empty note marked as deleted), and the server can tell
  which files are that small.
- From the 5th wrong PIN in a row, each further attempt waits longer: 30 s,
  then doubling up to 1 hour. A correct PIN resets the counter.
- While unlocked, the DEK and the decrypted notes live only in memory. They
  are dropped when the diary locks. Search runs in memory; no plaintext
  index is written to disk. The smart search index (`semantic.nikki`) is
  sealed with the DEK like a note, under its own associated data, and is
  never uploaded.
- Changing the PIN re-wraps the DEK only; notes are not re-encrypted.
- The SFTP host key is pinned on the first successful connection (trust on
  first use): Test connection, Save or the first backup. Settings shows the
  pinned fingerprint (`SHA256:...`, as printed by `ssh-keygen -l`). If the
  key changes later, backups stop until you confirm the new key in
  Settings, which shows the saved key next to the one the server presents.
- Android's own cloud backup and device-to-device transfer are turned off
  for Nikki. The device secret lives in the Android Keystore and cannot be
  copied, so a copied vault could not be opened with the PIN anyway; Nikki's
  encrypted SFTP backup is the only backup. If the device secret is ever
  lost (for example after the Keystore is reset), the lock screen says so
  and asks for the recovery phrase instead of counting wrong PINs.
- The recovery phrase field, the phrase check during setup and the SFTP
  password ask the keyboard not to learn what is typed. The PIN pad is part
  of the app and never uses the system keyboard.
- The SFTP credentials are kept in secure storage on the phone and never in
  this repository.

## Building

Requirements: Flutter (stable channel, Dart 3.14 or later) and the Android
SDK. The app targets Android 8.0 (API 26) and later. Building and testing
also need a C toolchain: libsodium is compiled by the `sodium` package's
build hook.

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`.
Install it with `flutter install --release` or `adb install`.

The UI strings live in `lib/l10n/app_en.arb` and `app_it.arb`. The Dart
code generated from them (`lib/l10n/app_localizations*.dart`) is committed;
`flutter pub get` or `flutter gen-l10n` regenerates it after an ARB edit.

The SFTP integration test needs a real server and skips itself unless
credentials are set in the environment (`NIKKI_SFTP_PORT` defaults to 23):

```sh
NIKKI_SFTP_HOST=... NIKKI_SFTP_USER=... NIKKI_SFTP_PASS=... \
  flutter test --tags integration
```

### Release signing

Without a signing key, release builds are signed with the debug key, which
is fine for trying the app but not for updates you want to keep installing.
To sign with your own key:

1. Create a keystore **outside this repository**, for example:

   ```sh
   keytool -genkey -v -keystore /path/outside/repo/nikki-release.jks \
     -keyalg RSA -keysize 4096 -validity 10000 -alias nikki
   ```

2. Create `android/key.properties` (it is gitignored):

   ```properties
   storeFile=/path/outside/repo/nikki-release.jks
   storePassword=...
   keyAlias=nikki
   keyPassword=...
   ```

   Use an absolute path for `storeFile`; a relative path is resolved from
   `android/app/`.

3. Run `flutter build apk --release`.

Back up the keystore and its passwords somewhere safe. Android only
installs an update signed with the same key, so losing it means
uninstalling the app (after making sure the backup is current) to install
a newly signed build.

## Backup setup

Any SFTP server that accepts password logins works. Nikki needs a host,
port, username, password and a folder; it creates the folder layout itself:

```
<folder>/vault.json            recovery-wrapped data key, no note content
<folder>/notes/<id>.nikki      one encrypted file per note
<folder>/organizer.nikki       encrypted favorites, albums and tags
```

The folder is relative to the account's login directory unless it starts
with `/`. The default is `nikki`. Nikki creates only the last folder level;
its parent must exist.

Nikki never overwrites another diary's backup. If the folder already holds
a `vault.json` from a different diary, Test connection and Save say "This
folder already holds a different diary's backup.", Save keeps the old
settings, and backups upload nothing. To move to a new phone, choose
**Restore from backup**, not **Create new diary**.

Use an account that can reach only this folder, so a leaked password
exposes nothing else.

### Hetzner Storage Box

A Storage Box sub-account restricted to one directory fits well:

1. In the Hetzner console, create a directory for the diary on the Storage
   Box, then create a **sub-account** whose base directory is that
   directory.
2. In the sub-account settings, enable **SSH support** (this enables SFTP
   on port 23) and **external reachability**, so the phone can connect from
   outside Hetzner's network. Other protocols (Samba, WebDAV, FTP) can stay
   off.
3. Note the sub-account's host name, user name and password from the
   console.
4. In Nikki, open **Settings → Backup** and enter the host, port `23`, the
   sub-account user name and password, and keep the folder `nikki` (it is
   created inside the sub-account's directory).
5. Tap **Test connection**, then **Save**. On the first successful
   connection Nikki pins the server's host key and shows its fingerprint
   under the form; compare it with the one in the Hetzner console if you
   like. Then tap **Back up now**.

Settings shows the time of the last successful backup and the last error,
if any (the raw error text is under **Details**). A failed upload is
retried at the next trigger. Changing the server, port, user name or folder
uploads everything again to the new destination at the next backup.

### When backups run

Like Google Keep, Nikki backs up after changes, not on a timer:

- About 10 s after you stop editing a note (changes are batched), while
  the app is open.
- After each change Nikki also queues a one-off Android WorkManager job
  that runs about a minute later, once the phone has a network connection.
  It delivers the change when the app was closed or the phone was offline.
  If the app already uploaded the change, the job finds nothing to do and
  ends without connecting. A network failure, or a run skipped because
  another backup was running, is retried with WorkManager's backoff.
  Android may delay the job (Doze, battery saver).
- When you save the server settings or finish an interrupted restore,
  like a change (a new server gets everything uploaded).
- When the app starts, only if something is still pending (for example
  after a failed run).
- When you tap **Back up now**. This always connects, even when nothing
  changed, so it also checks that the server works.

Before connecting, a run compares the local files with
`backup_state.json`. If nothing changed, the destination is the same and
the last run did not fail, it ends without opening a connection. A run
uploads only files whose content changed since the last successful upload.
It works while the diary is locked because it only copies files that are
already encrypted; it never needs the PIN. There is no periodic job, no
foreground service, no permanent connection and no location or sensor use:
an idle phone spends no network or battery on backups.

## Restore

You need the SFTP credentials and the 24-word recovery phrase.

1. Install Nikki on the new phone and choose **Restore from backup**.
2. Enter the server details and tap **Test connection**.
3. Type the recovery phrase. Case, extra spaces and line breaks do not
   matter; a mistyped word is reported as such.
4. Choose a new PIN.
5. Nikki downloads every note, checks that each one decrypts, then the
   favorites, albums and tags, and opens the diary. Later backups upload only
   what changes.

Keep the app open until the download finishes; Back is disabled meanwhile.
If the restore is interrupted anyway (the app is closed or the connection
drops), open Nikki again, enter the new PIN and tap **Finish restoring** to
download the remaining notes. **Not now** postpones it; Settings then shows
**Finish restoring**.

**Forgot your PIN?** On the lock screen, tap **Forgot PIN?**, enter the
recovery phrase and choose a new PIN. No server is needed.

## Limitations

- **No biometric unlock, by design.** Android only tells the app that *some*
  enrolled fingerprint or face matched, not whose, so it cannot guarantee
  that only you open the diary. The PIN is the only way in.
- **Losing both the PIN and the recovery phrase means losing the notes.**
  There is no reset, no account and no back door. Keep the phrase on paper
  in a safe place.
- **The backup is a backup, not sync.** It is meant for restoring on a new
  phone. Using the same backup folder from two phones at once is not
  supported, and changes are not merged.
- **The background backup is best effort.** Android decides when the
  queued job runs and may delay it to save battery. Opening the app or
  tapping "Back up now" backs up right away.
- **Exports are plaintext.** Settings > Export notes (after a warning and
  your PIN) saves every note as an unencrypted JSON file where you choose.
  Anyone who gets that file can read your notes, so delete it when done.
- Text only: no images or attachments. Android only.

## Reporting a security issue

Please do not open a public issue for a vulnerability. Use GitHub's
**Report a vulnerability** button in the repository's **Security** tab,
which reaches the maintainer privately.

## Contributing

Issues and pull requests are welcome. Run `flutter analyze` and
`flutter test` before opening a pull request; UI strings go in both
`lib/l10n/app_en.arb` and `lib/l10n/app_it.arb`.

## Acknowledgements

The UI was designed and reviewed with the help of the **cerebro-design**
and **cerebro-audit** Claude Code skills from
[cerebro](https://github.com/mattparadis/cerebro-flutter).

## License

Nikki is free software: you can redistribute it and/or modify it under the
terms of the GNU General Public License as published by the Free Software
Foundation, either version 3 of the License, or (at your option) any later
version. It is distributed WITHOUT ANY WARRANTY. See [LICENSE](LICENSE).
