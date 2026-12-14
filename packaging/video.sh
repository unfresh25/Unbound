#!/bin/bash
# Video playback for Unbound's Wine: GStreamer 1.28 (x86_64, from conda-forge) and a small FFmpeg
# built here with decoders only. Everything is LGPL or more permissive.
#
#   video.sh prepare <dir>          download the pinned packages into <dir>/root, build FFmpeg into <dir>/ffmpeg
#   video.sh bundle <dir> <wine>    copy the plugins Wine uses, and the libraries they need, to <wine>/lib/gstreamer
#
# prepare needs zstd, nasm and Homebrew's glib (its glibconfig.h isn't in conda's runtime package).
set -euo pipefail

CONDA="https://conda.anaconda.org/conda-forge/osx-64"
PACKAGES="
gstreamer-1.28.10-hb6261f6_0 8107885043e033c5eaa08de8f0774120a32a7b96ef6a7c03adbc9a452f1ab6e9
gst-plugins-base-1.28.10-hd0b105c_0 256102bd6daf0b1a097e529064bc0ed7d57114107912a2f6c405e356920df119
gst-plugins-good-1.28.10-h6e6c31a_0 efdf9af01c1aeb0fb56a1c6ad96ad5b10977c00c319f69ade5e9c3cade828baa
gst-plugins-bad-1.28.10-pl5321h2b50455_0 e13f802e82a71ef008d995917c68570f5e56ce043685e98019f5f7a7c75bd651
gst-libav-1.28.10-hfe22e5e_1 2c46b2e723d020ab7fd74bb2122bd88a3976e112d7a15665ac77400e871e9ddf
libglib-2.90.2-hb20faa6_0 1cb1d179c52e24a0a5aa23588e642b7cd8e6f6e553329cbfb6fc0ca042c192d4
libintl-1.0-h98e67c8_1 fe38477e0ffc81b4d5c0c53afd43d8c5feedeee8d9cd132643c87529964f4756
libiconv-1.18-h4ae439b_3 2389e03a58ed0f5e8f2469eb4d4ba80d0af378b38854ae5eee65e5b641244082
pcre2-10.49-h31793e3_0 2937e932b0de85d38990dd10fa163a8b9c0ae552310c89f27252afcd34115d63
libffi-3.7.0-h6b3a05b_1 c4793041226c87f987b9903e6503b76f02f52855cc193be2729ac127e600529b
libzlib-1.3.2-ha1762fc_4 6251fd09aed83011533d5ad3aa5ea3734a4f6bf930284129bc95c7963cb45e05
bzip2-1.0.8-h374f1ed_10 4ed83961876dc8844a6f0df49c07b408efbaea275ffb0b37133e24c006990b3a
"
# Must keep the library versions conda's gst-libav was linked against (libavcodec 63, libavutil 61).
FFMPEG_VERSION="9.1"
FFMPEG_SHA256="1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433"

DECODERS="h264,hevc,vp8,vp9,mpeg1video,mpeg2video,mpeg4,msmpeg4v1,msmpeg4v2,msmpeg4v3,wmv1,wmv2,wmv3,vc1,mjpeg,cinepak,indeo3,indeo4,indeo5,msvideo1,h263,flv,theora,bink,binkaudio_dct,binkaudio_rdft,aac,aac_latm,mp1,mp2,mp3,ac3,eac3,wmav1,wmav2,wmapro,wmalossless,wmavoice,xma1,xma2,vorbis,opus,flac,alac,adpcm_ms,adpcm_ima_wav,pcm_s16le,pcm_s24le,pcm_f32le,pcm_u8"
DEMUXERS="asf,xwma,avi,mov,matroska,bink,mpegps,mpegts,wav,mp3,ogg"
PARSERS="h264,hevc,vp8,vp9,mpegvideo,mpeg4video,vc1,aac,aac_latm,mpegaudio,ac3,opus,vorbis,flac"

# decodebin and what it can find for the containers and codecs games ship.
PLUGINS="coreelements playback typefindfunctions videoconvertscale audioconvert audioresample videofilter deinterlace isomp4 matroska avi flv wavparse id3demux audioparsers videoparsersbad mpegtsdemux mpegpsdemux libav"

fetch() { curl -fsSL --retry 4 -o "$2" "$1"; echo "$3  $2" | shasum -a 256 -c - >&2; }

prepare() {
  mkdir -p "$1/packages" "$1/root"
  local dir; dir="$(cd "$1" && pwd)"
  local name sha
  while read -r name sha; do
    [ -n "$name" ] || continue
    fetch "$CONDA/$name.conda" "$dir/packages/$name.conda" "$sha"
    unzip -qo "$dir/packages/$name.conda" -d "$dir/packages/$name"
    zstd -dqc "$dir/packages/$name"/pkg-*.tar.zst | tar -xf - -C "$dir/root"
  done <<< "$PACKAGES"
  # Development names conda leaves out of the runtime package.
  local lib; for lib in glib gobject; do ln -sf "lib$lib-2.0.0.dylib" "$dir/root/lib/lib$lib-2.0.dylib"; done
  mkdir -p "$dir/root/lib/glib-2.0/include"
  cp "$(brew --prefix glib)/lib/glib-2.0/include/glibconfig.h" "$dir/root/lib/glib-2.0/include/"

  fetch "https://ffmpeg.org/releases/ffmpeg-$FFMPEG_VERSION.tar.xz" "$dir/ffmpeg-$FFMPEG_VERSION.tar.xz" "$FFMPEG_SHA256"
  tar -xJf "$dir/ffmpeg-$FFMPEG_VERSION.tar.xz" -C "$dir"
  (
    cd "$dir/ffmpeg-$FFMPEG_VERSION"
    ./configure --prefix="$dir/ffmpeg" --install-name-dir=@rpath \
      --enable-cross-compile --arch=x86_64 --target-os=darwin \
      --cc="/usr/bin/clang -arch x86_64 -mmacosx-version-min=11.0" \
      --disable-static --enable-shared --disable-programs --disable-doc --disable-autodetect \
      --disable-network --disable-everything --disable-avdevice \
      --enable-decoder="$DECODERS" --enable-demuxer="$DEMUXERS" --enable-parser="$PARSERS" \
      --enable-filter=scale,format,aresample,yadif,bwdif,movie \
      --enable-bsf=h264_mp4toannexb,hevc_mp4toannexb,extract_extradata
    # conda's FFmpeg libraries re-export one another, and its gst-libav looks for symbols accordingly.
    make -j"$(sysctl -n hw.logicalcpu)" LD_LIB='-Wl,-reexport-l%'
    make install LD_LIB='-Wl,-reexport-l%'
  ) > "$dir/ffmpeg.log" 2>&1 || { tail -30 "$dir/ffmpeg.log"; exit 1; }
}

bundle() {
  local from="$1" out="$2/lib/gstreamer" name
  mkdir -p "$out/gstreamer-1.0"
  for name in $PLUGINS; do cp "$from/root/lib/gstreamer-1.0/libgst$name.dylib" "$out/gstreamer-1.0/"; done

  add() { # every @rpath library the given file needs, and what those need
    local need source
    for need in $(otool -L "$1" | awk '/@rpath\// { sub(/.*@rpath\//, "", $1); print $1 }'); do
      case "$need" in "$(basename "$1")" | ntdll.so | winegstreamer.so) continue ;; esac
      [ -e "$out/$need" ] && continue
      case "$need" in libav* | libsw*) source="$from/ffmpeg/lib/$need" ;; *) source="$from/root/lib/$need" ;; esac
      [ -e "$source" ] || { echo "missing $need (needed by $(basename "$1"))" >&2; exit 1; }
      cp -L "$source" "$out/$need"
      chmod u+w "$out/$need"
      add "$out/$need"
    done
  }
  add "$2/lib/wine/x86_64-unix/winegstreamer.so"
  local file
  for file in "$out"/gstreamer-1.0/*.dylib; do add "$file"; done
  for file in "$out"/libav*.dylib "$out"/libsw*.dylib; do install_name_tool -add_rpath @loader_path/ "$file"; done
  for file in "$out"/*.dylib "$out"/gstreamer-1.0/*.dylib; do codesign --force --sign - "$file" 2>/dev/null; done
}

case "${1:-}" in
  prepare) prepare "$2" ;;
  bundle) bundle "$2" "$3" ;;
  *) sed -n '2,9p' "$0"; exit 64 ;;
esac
