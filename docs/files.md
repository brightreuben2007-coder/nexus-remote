# Files between a paired phone and PC

Open **FILES** on the phone while connected. Keep it open until the transfer finishes. Use one file at a time, up to 16 MiB. There is no shared folder or remote directory browser.

## Phone to PC

1. Tap **Send File** and choose a document in Android's picker.
2. Check the device, name and size in the Windows offer.
3. Click **Accept and Save As** and choose a new name. Windows never replaces an existing file.
4. Wait for completion before opening it yourself.

## PC to phone

1. Select the connected phone under **Paired Devices** on Windows. Click **Send File** and choose a file.
2. In **FILES** on the phone, check the offer and tap **Accept File**.
3. When verification completes, choose a destination in Android's Save dialog.

## Limits and tests

Only accept files you expect. A verified checksum checks the transfer, not whether the document is safe. NEXUS does not launch files or scan for malware. Use the normal controls to decline or cancel before saving starts. Cancel in Android's Save dialog to discard a verified download. A disconnect after saving may leave a complete file without confirmation. An interrupted external document provider may leave a partial file. Check the destination before retrying.

Each side buffers at most one transfer of up to 16 MiB, with additional temporary copies during checks and platform calls. Names are limited to 150 characters without path separators, Windows reserved names or control characters. Transfers expire after three minutes of inactivity. There is no resume or batch mode. No broad storage permission is requested.

For device testing use an unimportant photo or text file in each direction. Try decline, cancel, duplicate names and disconnect. Check that SCREEN has no playback button and that MEDIA still controls PC volume.
