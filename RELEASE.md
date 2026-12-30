# Moss 2.0.0 for Android

**Keep your old installation until you have recovered and verified your private files.** This release uses a new signing key and package ID, `com.moss.gallery.v2`. Both versions can stay installed. Android prevents v2 from accessing the old private folder. Unlocking an item in v1 temporarily returns it to the public gallery, where other apps may see or back it up. Check your sync settings first.

## What to try

- Open Locked folder for encrypted storage, private albums, camera capture, app lock and optional device authentication. Export an encrypted archive and test importing it before relying on it. Keep your passphrase separately.
- Long press a photo and open Tools for Safe Show, Guest grid, clean JPEG sharing, nested albums, tags, journal entries, voice notes, photo books, compression, best-shot comparison and Places.
- Select photos for on-device text and object indexing. Search can find words in indexed photos. Face detection counts faces and does not recognize individuals.
- Adjust brightness, contrast and saturation. Select a video to trim at keyframes or remove audio.
- The new launcher icon accompanies faster paging and streamed duplicate checks.

## Known limits

Use copies for testing. Vault migration, camera capture, biometric prompts, backup recovery and large libraries still require physical Android testing. The vault backup covers private media and its catalog only. Journal and voice notes are outside the vault. Safe Show restricts navigation within Moss and cannot lock down Android. A new install cannot recover lost keys or a forgotten archive password.

The signing certificate SHA-256 is `10:40:12:AE:62:8E:A4:7F:93:1A:4F:48:75:04:F9:C9:40:4B:AF:0E:33:DA:17:9A:49:60:58:B0:B7:8A:76:18`.
