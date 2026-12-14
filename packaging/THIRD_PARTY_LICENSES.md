# Third-party software in Unbound's Wine runtime

This archive is Wine built from CodeWeavers' CrossOver sources, plus libraries it loads at run time. Each component keeps its own license. Unbound's own code (the app) is MIT-licensed and is not part of this archive.

## Wine (CrossOver sources)

- License: GNU LGPL 2.1 or later. See `COPYING.LIB` and `LICENSE` next to this file; authors are in `AUTHORS`.
- Corresponding source: `crossover-sources-<version>.tar.gz`, attached to the same GitHub release as this archive (also at https://media.codeweavers.com/pub/crossover/source/).
- Unbound's modifications: the patches in `patches/wine/` of https://github.com/unfresh25/Unbound at the release's tagged commit. The build recipe is `.github/workflows/build-wine.yml` in the same commit.

## Wine Mono and Wine Gecko

`share/wine/mono` and `share/wine/gecko` hold the unmodified installers published by the Wine project (https://dl.winehq.org/wine/wine-mono/, https://dl.winehq.org/wine/wine-gecko/). Wine Mono is MIT-licensed with components under other free licenses; Wine Gecko is MPL 2.0. Sources: https://gitlab.winehq.org/mono/wine-mono and https://gitlab.winehq.org/wine/wine-gecko.

## Libraries in `lib/`

Taken unmodified from Gcenx's macOS Wine 11.23 build (https://github.com/Gcenx/macOS_Wine_builds/releases/tag/11.23), which builds them from upstream sources with MacPorts. The upstream projects and licenses:

| Library | License | Source |
|---|---|---|
| GnuTLS (`libgnutls`, `libgnutlsxx`) | LGPL 2.1+ | https://www.gnutls.org |
| Nettle (`libnettle`, `libhogweed`) | LGPL 3+ / GPL 2+ | https://www.lysator.liu.se/~nisse/nettle/ |
| GMP (`libgmp`, `libgmpxx`) | LGPL 3+ / GPL 2+ | https://gmplib.org |
| libtasn1 | LGPL 2.1+ | https://www.gnu.org/software/libtasn1/ |
| libidn2 | LGPL 3+ / GPL 2+ | https://www.gnu.org/software/libidn/ |
| libunistring | LGPL 3+ / GPL 2+ | https://www.gnu.org/software/libunistring/ |
| p11-kit (`libp11-kit`, `p11-kit-proxy`) | BSD-3-Clause | https://p11-glue.github.io/p11-glue/p11-kit.html |
| GNU libiconv (`libiconv`, `libcharset`) | LGPL 2.1+ | https://www.gnu.org/software/libiconv/ |
| GNU gettext (`libintl`) | LGPL 2.1+ | https://www.gnu.org/software/gettext/ |
| FreeType | FreeType License / GPL 2 | https://freetype.org |
| libpng | libpng License | http://www.libpng.org |
| zlib (`libz`) | zlib License | https://zlib.net |
| bzip2 (`libbz2`) | bzip2 License | https://sourceware.org/bzip2/ |
| Brotli | MIT | https://github.com/google/brotli |
| XZ Utils (`liblzma`) | 0BSD / public domain | https://tukaani.org/xz/ |
| LZ4 | BSD-2-Clause | https://lz4.org |
| Zstandard (`libzstd`) | BSD-3-Clause | https://facebook.github.io/zstd/ |
| libxml2, libxslt, libexslt | MIT | https://gitlab.gnome.org/GNOME/libxml2 |
| ICU (`libicu*`) | Unicode License | https://icu.unicode.org |
| libffi | MIT | https://sourceware.org/libffi/ |
| SDL2 | zlib License | https://libsdl.org |
| MoltenVK | Apache 2.0 | https://github.com/KhronosGroup/MoltenVK |
| Vulkan Loader (`libvulkan`) | Apache 2.0 | https://github.com/KhronosGroup/Vulkan-Loader |
| libpcap | BSD-3-Clause | https://www.tcpdump.org |
| libinotify-kqueue (`libinotify`) | MIT | https://github.com/libinotify-kqueue/libinotify-kqueue |
| MacPorts legacy support | MIT / APSL | https://github.com/macports/macports-legacy-support |

To get the exact source a library in this table was built from, use the MacPorts port of the same name at the version shipped in Gcenx's release. If you need a copy of any LGPL source and can't find it, open an issue at https://github.com/unfresh25/Unbound and we'll provide it.

## Video playback in `lib/gstreamer/`

`packaging/video.sh`, at the release's commit, lists every package with its version and checksum. FFmpeg is compiled there from unmodified source, attached to the same release, with only LGPL decoders (no GPL or non-free parts). The rest are unmodified conda-forge builds; each one's recipe and source are at `https://github.com/conda-forge/<package>-feedstock`.

| Library | License | Source |
|---|---|---|
| GStreamer, its base, good and bad plugins, and gst-libav | LGPL 2.1+ (parts LGPL 2.0+) | https://gstreamer.freedesktop.org |
| FFmpeg (`libav*`, `libsw*`) | LGPL 2.1+ | https://ffmpeg.org |
| GLib | LGPL 2.1+ | https://gitlab.gnome.org/GNOME/glib |
| GNU gettext (`libintl`), GNU libiconv | LGPL 2.1+ | https://www.gnu.org/software/ |
| PCRE2 | BSD-3-Clause | https://github.com/PCRE2Project/pcre2 |
| libffi | MIT | https://sourceware.org/libffi/ |
| zlib | zlib License | https://zlib.net |
| bzip2 | bzip2 License | https://sourceware.org/bzip2/ |

## In the Unbound app

### Sparkle

Unbound updates itself with Sparkle 2.11.0, unmodified (MIT, with parts under BSD-2-Clause, zlib and MIT licenses). https://sparkle-project.org. Full text: `App/Licenses/Sparkle.txt`, inside the app as `Sparkle.txt`.

### Hugeicons (free icons)

The app's icons (`App/Assets.xcassets/icon-*`) come from Hugeicons' free set, `@hugeicons/core-free-icons`, exported with `scripts/export-hugeicons.mjs`. https://hugeicons.com

```
MIT License

Copyright (c) 2025 Hugeicons

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

### Steam logo

`App/Assets.xcassets/store-steam` is the Steam icon from Simple Icons (`simple-icons@13.21.0/icons/steam.svg`). https://simpleicons.org

- Steam logo — Simple Icons (CC0 1.0); trademark of Valve Corporation, used only to identify the game's store.
