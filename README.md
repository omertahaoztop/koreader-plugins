# KOReader plugins

Two small plugins for [KOReader](https://github.com/koreader/koreader), built for a calmer reading habit on e-ink.

| Plugin | What it does | Needs |
|---|---|---|
| [Sleep streak](#sleep-streak) | Draws a sleep screen with the book's cover, your progress, this week's reading days, your streak and a daily goal | KOReader's built-in Reading statistics plugin |
| [BookOrbit auto-download](#bookorbit-auto-download) | Downloads books from your BookOrbit server that are not on the device yet, whenever the network comes up | A [BookOrbit](https://github.com/bookorbit/bookorbit) server and its KOReader plugin 2.5 or newer |

Both run on KOReader v2026.07.1 on an Onyx Boox Go Color 7 (Android). The non-Android sleep screen toggle is verified against KOReader's source, not on hardware. The menus are in English, and in Turkish when KOReader's language is Turkish.

These plugins are unofficial and not affiliated with KOReader or BookOrbit.

## Install

1. Download the zip for the plugin you want from the [latest release](../../releases/latest).
2. Extract it into KOReader's `plugins` folder, so you end up with `koreader/plugins/sleepstreak.koplugin/` or `koreader/plugins/bookorbit_autodownload.koplugin/`.
3. Restart KOReader.

Both plugins show up in the Tools menu (the wrench icon). Sleep streak appears only while a book is open.

## Sleep streak

While you read, the plugin keeps an image up to date with:

- the cover, title and author of the open book,
- a progress bar with page numbers,
- this week's days: filled when you met your goal, a lighter tint after five minutes of reading, a ring around today,
- your streak of days with at least five minutes of reading, and today's minutes against your goal.

Reading time comes from KOReader's Reading statistics plugin, so keep it enabled. Set the goal in Tools → Sleep streak → Daily goal (5 to 120 minutes, default 15).

**Devices where KOReader draws the sleep screen** (Kobo, most Kindle models, reMarkable, Cervantes): tick Tools → Sleep streak → Use as KOReader sleep screen. This points KOReader's "custom image" sleep screen at the plugin's image and turns off the "Sleeping" message box that would otherwise cover it. Unticking restores your previous sleep screen settings. The image is saved to `koreader/sleepstreak.png`.

**Android:** the system draws the sleep screen, not KOReader. The image is saved to `Pictures/KOReader/sleepstreak.png`. Pick it as the sleep or lock screen image in your device's settings (on Onyx Boox, in the screensaver settings). Tools → Sleep streak → Where is the image? shows the exact path.

The image is refreshed a few seconds after you turn a page, at most once a minute, and when you close the book.

## BookOrbit auto-download

[BookOrbit](https://github.com/bookorbit/bookorbit) is a self-hosted library server with a KOReader plugin for sync. That plugin downloads books only when you ask it to. This one fetches the missing ones by itself.

**Read this first:** it downloads your whole library to the device. There is no filter by series, format or size, and no free-space check. Automatic downloads are **off** until you tick Tools → BookOrbit auto-download → Enabled. If you only want a few books, leave it off and download them from BookOrbit's catalog instead. Set KOReader's home folder to a directory meant for books first, so the plugin does not scan your whole storage.

Once enabled, it checks:

- 20 seconds after KOReader starts, after the device wakes up and the network is back, and when KOReader connects to a network,
- at most every 10 minutes and at most 10 books at a time; Tools → BookOrbit auto-download → Check now has no limits.

It uses the BookOrbit plugin's connection and settings, so there is nothing to sign in to. Books land in the same folder and layout as BookOrbit's own downloads (KOReader's download folder if you set one, otherwise its home folder, for example `Books/Standalone/Author - Title.epub`).

How it decides and writes:

- A book counts as on the device when any of its files is there with the same content (KOReader's partial MD5), anywhere under the download folder. Renaming or moving a book inside that folder does not trigger a new download.
- One file per book, in this order: EPUB, PDF, FB2, MOBI, AZW3, DjVu, CBZ. Audiobooks are skipped.
- A download goes to a temporary `.autodl-<id>.part` file first and is renamed only when its hash matches the server. Leftover temporary files are cleaned up on the next check. An existing file is never overwritten; a name clash gets ` (2)`.
- A book whose file keeps coming back broken is tried three times, then waits for Check now or for its file to change on the server. Network drops do not count against it, and a check stops when the connection is lost.
- Books deleted on the server stay on the device. Books you delete on the device come back while they are still on the server.
- A notification appears only when something was downloaded. Check now also reports "No new books" and errors.

It turns itself off when the BookOrbit plugin is missing, older than 2.5 or a different major version, since it relies on that plugin's internal API.

## Development

The selection logic, translations and streak math are plain Lua and have tests that run without KOReader:

```sh
for t in tests/*_test.lua; do TZ=Europe/Berlin luajit "$t"; done
```

Tagging `v…` builds one zip per plugin and attaches them to a GitHub release.

The rest needs a device. Plugin logs go to KOReader's log (`adb logcat | grep -E 'sleepstreak|bookorbit_autodownload'` on Android).

## License

[AGPL-3.0](LICENSE), the same as KOReader.
