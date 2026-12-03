# Fetch, convert and compress files: for servers and desktops.
{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    ffmpeg-headless
    yt-dlp
    brotli
    zopfli
    rtorrent
    par2cmdline
    imagemagick
    get_iplayer
    poppler-utils
  ];
}
