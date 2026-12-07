Golden vault written by Nikki 1.0 (commit 3765f3c), for
test/vault/vault_1_0_compat_test.dart.

TEST-ONLY DUMMY SECRETS. The device secret, PIN (246810) and recovery
phrase below protect nothing but this one sample note; they were made up
for this fixture and are safe to commit.

- vault.json            1.0 vault (Argon2id 19456 KiB, 2 passes, 1 lane)
- notes/<id>.nikki      one note saved by 1.0's NoteRepository
- device_secret.b64     the device secret (base64) of the fake secret store
- phrase.txt            the 24-word recovery phrase returned by create

Never regenerate these files with newer code: their value is that 1.0
wrote them.
