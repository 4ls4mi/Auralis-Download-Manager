# Auralis Download Manager

[العربية](https://github.com/4ls4mi/Auralis-Download-Manager/blob/main/README.ar.md) · [Español](https://github.com/4ls4mi/Auralis-Download-Manager/blob/main/README.es.md) · [Français](https://github.com/4ls4mi/Auralis-Download-Manager/blob/main/README.fr.md) · [Deutsch](https://github.com/4ls4mi/Auralis-Download-Manager/blob/main/README.de.md) · [Português](https://github.com/4ls4mi/Auralis-Download-Manager/blob/main/README.pt-BR.md) · [简体中文](https://github.com/4ls4mi/Auralis-Download-Manager/blob/main/README.zh-CN.md)

Auralis is a free, open-source download manager for Windows, made of glass. Its windows show and bend whatever is behind them, selections glide from one place to the next, and your downloads arrive over several connections at once. It checks and repairs interrupted downloads, and it speaks English, Arabic, Spanish, Chinese and more.

[**Download for Windows x64**](https://github.com/4ls4mi/Auralis-Download-Manager/releases/latest#assets) · [Browser extension](https://chromewebstore.google.com/detail/auralis-download-manager/bobmhloppnfipdjjncalidjenegfgebg) · [Release notes](https://github.com/4ls4mi/Auralis-Download-Manager/releases)

![The Auralis window over a sunset, with three downloads running](docs/images/auralis/glass/library.webp)

## See it move

**Selections glide.** The highlight travels between downloads, categories, side tools, top buttons and settings instead of jumping.

![The highlight gliding between downloads and categories](docs/images/auralis/glass/gliding.gif)

**The glass is live.** On Windows 11 it follows your wallpaper and the windows behind Auralis, and its edges bend them like a real pane. Earlier Windows versions show the wallpaper.

![The Auralis window moving over a picture that shines through it](docs/images/auralis/glass/glass.gif)

**Every connection is visible.** Open a download to see its pipes, its speed and each part filling up. Compact view keeps the essentials.

![A download window with its connection pipes and speed graph, changing to compact view](docs/images/auralis/glass/transfer.gif)

## A guide for your first launch

Seven pages of loose glass shards rearrange around moving examples while you choose a language, connect your browser, install the video helpers and pick a look. The tour plays on a small copy of Auralis inside the guide. **Skip**, **Back** and **Next** never move.

![The first-launch guide moving through its pages](docs/images/auralis/glass/guide.gif)

You can open it again with **Set up Auralis** in Settings.

## Make it yours

A new installation starts with **Violet Rail Wide Sweep**, the look in these pictures. Every theme except the classic ones has the same glass options: one whole window or separate shards, what sits behind the shards, and levels for frost, tint, edge refraction and color.

![Auralis changing between Coral Slate, Porcelain, Black Ceramic, Fractured Acrylic and shard windows](docs/images/auralis/glass/themes.gif)

| Coral Slate | Porcelain |
| --- | --- |
| ![Coral Slate](docs/images/auralis/glass/theme-coral-slate.webp) | ![Porcelain, a light theme](docs/images/auralis/glass/theme-porcelain.webp) |
| **Fractured Acrylic** | **Violet Rail in shards** |
| ![Fractured Acrylic](docs/images/auralis/glass/theme-fractured-acrylic.webp) | ![Violet Rail Wide Sweep cut into shards](docs/images/auralis/glass/theme-violet-shards.webp) |

Settings shows when a page holds more than you can see: a count of its pages, a strip with its sections, and a note naming what comes further down.

![Moving through Settings and its sections](docs/images/auralis/glass/settings.gif)

Save your look to a file, or start from someone else's. [Theme file format](docs/auralis-theme-format.md)

## Download from your browser

Point at a video thumbnail and press the Auralis button to choose a quality, the sound only, or subtitles. The popup lists your downloads and lets you stop, resume or remove them.

![Choosing a video quality from the button on a thumbnail](docs/images/auralis/glass/extension.gif)

![The Auralis popup over a web page](docs/images/auralis/glass/extension-popup.webp)

The page in these pictures is a sample. Which videos work depends on the site, and quality lookup needs the optional yt-dlp helper.

## More of the app

| Before a download starts | Compact view |
| --- | --- |
| ![Choosing the folder, with the space left on the drive](docs/images/auralis/glass/start-download.webp) | ![The main window in compact view](docs/images/auralis/glass/compact.webp) |

| Download window | Arabic, right to left |
| --- | --- |
| ![Status, connections and speed of one download](docs/images/auralis/glass/transfer.webp) | ![The Auralis window in Arabic](docs/images/auralis/glass/arabic.webp) |

- **Check your destination.** The start window shows the drive's free space now and after the download.
- **Fix an expired link.** Use **Refresh download address** when the host supports resuming.
- **Torrents.** Pick the files you want and watch the peers.
- **Queues, schedules and speed limits.** Start and stop at the times you choose.
- **Tray.** Hide a download and follow it from its own tray icon. The tray menu is glass too.
- **Move to another PC.** Stop your downloads, then create a backup. Backups leave out passwords and browser cookies.

## What Auralis adds

Auralis is a GPL-3.0 fork of [Mister Download Manager](https://github.com/anefzaoui/misterdownloadmanager). Both offer multi-connection downloads, pause and resume, browser capture, queues, scheduling, speed limits, and torrents. The differences below are based on the documented features in MDM v0.5.2. [MDM v0.5.2 documentation](https://github.com/anefzaoui/misterdownloadmanager/tree/v0.5.2/docs)

| Feature | Auralis | Mister Download Manager v0.5.2 |
| --- | --- | --- |
| Interface and themes | HyperGlass windows that show and bend what is behind them, glass or shard panels in every theme except the classic ones, a compact view, image or video backgrounds, and editable JSON theme import and export. | Desktop-style themes, dark mode, scaling, and editable theme files. |
| Transfer indicators | 15 glass progress bars, connection pipes with depth, and rounded speed graphs. Choose the material and colors of each on its own. | Download progress and connection activity with theme-level progress shape and color controls. |
| Saved-data check and repair | Verify downloaded blocks against recorded hashes and re-download changed ranges from a compatible HTTP source. | Resume and refresh download links, verify a file against a known checksum, and recheck torrent pieces. |
| Direct-to-torrent recovery | Find an Internet Archive candidate or compare a torrent or magnet for an interrupted direct download. Reuse verified pieces and keep the original partial. | Reuse existing bytes when starting a torrent against matching files. |
| Download backup | Export preferences, history, queues, completed files, and supported partials in an archive you can restore to a new destination. A settings-only JSON is also available. | Portable profile folder and link-list import and export. |
| Arabic typography and scaling | Arabic right-to-left layout, separate English and Arabic font pickers with live previews, and independent text and interface scaling. The Windows installer bundles fonts for both. | Arabic RTL and broad language support, with theme-level font sizing. |

Saved-data checks cover blocks with recorded hashes. HTTP repair needs a compatible source that supports byte ranges. Auralis can only reuse torrent pieces that verify, and recovery needs available peers. Automatic fallback is off by default. It can continue after direct retries fail if a single candidate passes verification and at least two saved pieces can be reused. Internet Archive searches send filename terms to the service.

## Install and connect a browser

1. Download the Windows x64 installer from the latest release and run it. GitHub lists a SHA-256 digest for each file. [Latest release](https://github.com/4ls4mi/Auralis-Download-Manager/releases/latest#assets)
2. Follow the guide. For Chrome or Edge, install the extension from the [Chrome Web Store](https://chromewebstore.google.com/detail/auralis-download-manager/bobmhloppnfipdjjncalidjenegfgebg). The release also has ZIP files for loading it unpacked in Chromium browsers and for temporary use in Firefox.
3. Press **+** to add a link, copy one, or send a download from your browser. Double-click a running download to open its window.

The last Debian 13 package is in [0.3.92](https://github.com/4ls4mi/Auralis-Download-Manager/releases/tag/v0.3.92) and the last Intel macOS package is in [0.3.91](https://github.com/4ls4mi/Auralis-Download-Manager/releases/tag/v0.3.91). They do not have the glass windows shown here.

## Guides and feedback

[English](docs/auralis-guide-drafts/en.md) · [العربية](docs/auralis-guide-drafts/ar.md) · [Español](docs/auralis-guide-drafts/es.md) · [Français](docs/auralis-guide-drafts/fr.md) · [Deutsch](docs/auralis-guide-drafts/de.md) · [Português](docs/auralis-guide-drafts/pt-BR.md) · [简体中文](docs/auralis-guide-drafts/zh-CN.md)

For a bug report, include the Auralis version, operating system, and steps to reproduce it. [Report an issue](https://github.com/4ls4mi/Auralis-Download-Manager/issues/new)

Planned distribution improvements include a bilingual download page, Windows package-manager listings, and an evaluation of installer signing. The latest stable packages are available on GitHub Releases. [All releases](https://github.com/4ls4mi/Auralis-Download-Manager/releases)

## Support and attribution

Patreon support is optional and helps me build more apps and tools and localize games into Arabic.

[![Donate on Patreon](https://img.shields.io/badge/Donate%20on-Patreon-C83740?style=for-the-badge&logo=patreon&logoColor=white)](https://www.patreon.com/c/Alsamii)

Auralis is distributed under the GNU GPL v3 and builds on Mister Download Manager by Ahmed Nefzaoui and contributors. [License](LICENSE) · [Attribution](ATTRIBUTION.md) · [Upstream project](https://github.com/anefzaoui/misterdownloadmanager)
