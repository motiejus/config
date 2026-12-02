# Fetch, convert and compress files: for servers and workstations, not
# the live desktop.
{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    ffmpeg
    pandoc
    yt-dlp
    get_iplayer
    brotli
    zopfli
    rtorrent
    imagemagick
    poppler-utils
  ];
}
