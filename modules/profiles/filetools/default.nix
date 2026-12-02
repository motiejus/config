# Fetch, convert and compress files: for servers and desktops.
{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    ffmpeg
    yt-dlp
    get_iplayer
    brotli
    zopfli
    rtorrent
    imagemagick
    poppler-utils
  ];
}
