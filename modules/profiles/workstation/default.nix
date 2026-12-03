{
  lib,
  pkgs,
  utils,
  config,
  ...
}:
let
  inherit (config.mj) username;

  brightness = pkgs.writeShellApplication {
    name = "brightness";
    text = builtins.readFile ./brightness;
  };
in
{
  imports = [
    ../linuxdesktop
    ../desktopapps
    ../devtools
    ../devtools/workstation.nix
    ../coding-agent
  ];

  config = {

    documentation = {
      enable = true;
      dev.enable = true;
      doc.enable = true;
      info.enable = true;
      man = {
        enable = true;
        man-db.enable = false;
        mandoc.enable = true;
      };
    };

    # for zig1 testing: run its cross builds on this host. `zig build
    # test-zig1 -fqemu -fwine --libc-runtimes /etc/zig-libc-runtimes`
    # (qemu and wine below).
    boot.binfmt = {
      # Every Linux system NixOS has a binfmt magic for, except those this
      # host runs natively. Windows stays with zig's -fwine (wow64 wine).
      emulatedSystems = lib.filter (
        s: lib.hasSuffix "-linux" s && !pkgs.stdenv.hostPlatform.canExecute (lib.systems.elaborate s)
      ) (lib.attrNames utils.binfmtMagics);
      # Run them locally without nix building for those systems.
      addEmulatedSystemsToNixSandbox = false;
    };
    environment = {
      enableDebugInfo = true;
      # <dir>/<glibc triple> as zig's --libc-runtimes reads it (x86-linux-gnu).
      etc."zig-libc-runtimes/i686-linux-gnu".source = pkgs.pkgsi686Linux.glibc;
    };

    services = {
      xserver.windowManager.awesome.enable = true;
      displayManager.defaultSession = "none+awesome";
    };

    programs.slock.enable = true;

    fonts.packages = with pkgs; [
      noto-fonts
      noto-fonts-cjk-sans
      noto-fonts-cjk-serif
      xkcd-font
    ];

    environment.systemPackages =
      with pkgs;
      [
        man-pages
        man-pages-posix
        qemu
        winetricks
        wineWow64Packages.full
        config.boot.kernelPackages.perf
        # used by rc.lua
        scrot
        xss-lock
        brightness
        qalculate-qt

        nicer
        bsdgames
        xinit
        lndir
        xeyes

        # desktop apps
        sox
        dillo
        sioyek
        cowsay
        xboard
        (kazam.override {
          python3Packages = pkgs.python311Packages;
        }) # alternative to gtk-recordMyDesktop
        pdftk
        motion
        csvkit
        scribus
        libwebp
        librsvg
        libheif
        fairymax
        nautilus
        pstoedit
        trayscale
        graphicsmagick
        netsurf-browser
        samsung-unified-linux-driver

        # development
        rr
        gcc
        tinycc
        wrk2
        pdal
        gdal
        poop
        flex
        bison
        tracy
        mbpoll # modbus poll
        kicad
        esptool
        neomutt
        freecad
        chromium
        binutils
        openscad
        patchelf
        valgrind
        musl.dev
        qgis-ltr
        bpftrace
        cppcheck
        wasmtime
        distrobox
        playwright
        postgresql
        bubblewrap
        glabels-qt
        joplin-desktop
        sweethome3d
        #diffoscope # broken on 2025-09-28, not used much
        openorienteering-mapper

        (texliveMedium.withPackages (
          ps: with ps; [
            lithuanian
            hyphen-lithuanian
            collection-binextra
            collection-bibtexextra
            collection-latexextra
            collection-publishers
          ]
        ))
      ]
      ++ (with pkgs.llvmPackages_22; [
        clang
        lld.dev
        llvm.dev
        clang-tools
        libllvm.dev
        libclang.dev
        llvm-manpages
        clang-manpages
        compiler-rt.dev
      ]);

    home-manager.users.${username} =
      { pkgs, config, ... }:
      {
        imports = [ ./plasma.nix ];

        xdg.configFile."awesome/rc.lua".source = ./rc.lua;

        programs = {
          ghostty.settings = {
            window-decoration = false;
            gtk-single-instance = true;
          };

          chromium = {
            enable = true;
            extensions = [
              { id = "cjpalhdlnbpafiamejdnhcphjbkeiagm"; } # ublock origin
              { id = "mdjildafknihdffpkfmmpnpoiajfjnjd"; } # consent-o-matic
            ];
          };

          firefox = {
            enable = true;
            package = pkgs.firefox-bin;
            configPath = ".mozilla/firefox";
            languagePacks = [
              "en-US"
              "lt"
            ];
            policies.DisableAppUpdate = true;
            profiles = {
              xdefault = {
                isDefault = true;
                settings = {
                  "app.update.auto" = false;
                  "browser.uidensity" = 1;
                  "browser.aboutConfig.showWarning" = false;
                  "browser.contentblocking.category" = "strict";
                  "browser.urlbar.showSearchSuggestionsFirst" = false;
                  "layout.css.prefers-color-scheme.content-override" = 0;
                  # Firefox 152 resolves the chrome color scheme to light on
                  # this session (no color-scheme preference from the desktop),
                  # regardless of the GTK theme. Force dark. Verified 2026-07-10:
                  # this single pref flips the chrome dark; a dark GTK theme
                  # alone does not.
                  "ui.systemUsesDarkTheme" = 1;
                  "signon.management.page.breach-alerts.enabled" = false;
                  "signon.rememberSignons" = false;

                  # go/
                  "browser.fixup.domainwhitelist.go" = true;
                };
                extensions.packages = with pkgs.nur.repos.rycee.firefox-addons; [
                  bitwarden
                  ublock-origin
                  consent-o-matic
                  multi-account-containers
                ];
              };
            };
          };

          msmtp.enable = true;
          mbsync.enable = true;
          neomutt.enable = true;
          notmuch.enable = true;

          tmux.extraConfig =
            let
              cmd = "${pkgs.extract_url}/bin/extract_url";
              cfg = pkgs.writeText "urlviewrc" "COMMAND systemd-run --user --collect xdg-open %s";
            in
            ''
              bind-key u capture-pane -J \; \
                save-buffer /tmp/tmux-buffer \; \
                delete-buffer \; \
                split-window -l 10 "${cmd} -c ${cfg} /tmp/tmux-buffer"
            '';
        };

        accounts.email = {
          maildirBasePath = "Maildir";

          accounts.mj = {
            primary = true;
            userName = "motiejus@jakstys.lt";
            address = "motiejus@jakstys.lt";
            realName = "Motiejus Jakštys";
            passwordCommand = "cat /home/${username}/.mail-appcode";
            imap.host = "imap.gmail.com";
            smtp.host = "smtp.gmail.com";

            mbsync = {
              enable = true;
              create = "maildir";
              patterns = [
                "*"
                "![Gmail]/All Mail"
              ];
            };

            msmtp = {
              enable = true;
            };

            notmuch = {
              enable = true;
              neomutt.enable = true;
            };

            neomutt = {
              enable = true;
              extraConfig = ''
                set index_format="%4C %Z %{%F %H:%M} %-15.15L (%?l?%4l&%4c?) %s"

                set mailcap_path = ${pkgs.writeText "mailcaprc" ''
                  text/html; ${pkgs.elinks}/bin/elinks -dump ; copiousoutput;
                  application/*; ${pkgs.xdg-utils}/bin/xdg-open %s &> /dev/null &;
                  image/*; ${pkgs.xdg-utils}/bin/xdg-open %s &> /dev/null &;
                ''}
                auto_view text/html
                unset record
                set send_charset="utf-8"

                macro attach 'V' "<pipe-entry>iconv -c --to-code=UTF8 > ~/.cache/mutt/mail.html<enter><shell-escape>firefox ~/.cache/mutt/mail.html<enter>"
                macro index,pager \cb "<pipe-message> env BROWSER=firefox urlscan<Enter>" "call urlscan to extract URLs out of a message"
                macro attach,compose \cb "<pipe-entry> env BROWSER=firefox urlscan<Enter>" "call urlscan to extract URLs out of a message"

                set sort_browser=date
                set sort=reverse-threads
                set sort_aux=last-date-received

                bind pager g top
                bind pager G bottom
                bind attach,index g first-entry
                bind attach,index G last-entry
                bind attach,index,pager \CD half-down
                bind attach,index,pager \CU half-up
                bind attach,index,pager \Ce next-line
                bind attach,index,pager \Cy previous-line
                bind index,pager B sidebar-toggle-visible
                bind index,pager R group-reply

                set sidebar_visible = yes
                set sidebar_width = 15
                bind index,pager \Cp sidebar-prev
                bind index,pager \Cn sidebar-next
                bind index,pager \Co sidebar-open
                bind index,pager B sidebar-toggle-visible
                set sidebar_short_path = yes
                set sidebar_delim_chars = '/'
                set sidebar_format = '%B%* %?N?%N?'
                set mail_check_stats
                set postponed="+[Gmail]/Drafts"
                mailboxes =btrfs
                mailboxes =Debian
                mailboxes =alerts
                mailboxes ="[Gmail]/Drafts"
                mailboxes ="[Gmail]/Starred"
                mailboxes ="[Gmail]/Sent Mail"

                source ${./notmuch-colors.muttrc}
              '';
            };
          };
        };

        services = {
          cbatticon.enable = true;
          blueman-applet.enable = true;
          syncthing.tray.enable = true;

          pasystray = {
            enable = true;
            extraOptions = [
              "--key-grabbing"
              "--notify=all"
            ];
          };

          screen-locker = {
            enable = lib.mkDefault true;
            xautolock.enable = false;
            lockCmd = ''${pkgs.bash}/bin/bash -c "${pkgs.coreutils}/bin/sleep 0.2; ${pkgs.xset}/bin/xset dpms force off; /run/wrappers/bin/slock"'';
          };
        };

        # https://github.com/nix-community/home-manager/issues/2064
        systemd.user.targets.tray = {
          Unit = {
            Description = "Home Manager System Tray";
            Requires = [ "graphical-session-pre.target" ];
          };
        };

        # thanks K900
        gtk = {
          enable = true;
          theme = {
            package = pkgs.kdePackages.breeze-gtk;
            name = "Breeze";
          };
          cursorTheme = {
            package = pkgs.kdePackages.breeze-icons;
            name = "Breeze_Snow";
          };
          iconTheme = {
            package = pkgs.papirus-icon-theme;
            name = "Papirus-Dark";
          };
          gtk2 = {
            configLocation = "${config.xdg.configHome}/gtk-2.0/gtkrc";
            extraConfig = ''
              gtk-alternative-button-order = 1
            '';
          };
          gtk3.extraConfig = {
            gtk-application-prefer-dark-theme = true;
            gtk-decoration-layout = "icon:minimize,maximize,close";
          };
          gtk4.theme = null;
          gtk4.extraConfig = {
            gtk-application-prefer-dark-theme = true;
            gtk-decoration-layout = "icon:minimize,maximize,close";
          };
        };

        # GTK4/libadwaita apps (gnome-calendar, ...) ignore the GTK theme and
        # the prefer-dark hint above; they only honour the freedesktop
        # color-scheme portal, which xdg-desktop-portal-gtk feeds from this
        # dconf key. Nothing on this awesome session sets it otherwise.
        dconf.settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";

        # Qt apps (okular, wireshark, libreoffice-qt) follow the KDE platform
        # theme, which reads the color scheme + widget style from kdeglobals
        # below.
        qt = {
          enable = true;
          platformTheme.name = "kde";
          style.name = "Breeze";
        };

        # kdeglobals feeds the Qt color scheme, icon theme and widget style.
        # The rest of a Plasma session does not run here -- this host is
        # awesome + slock.
        mj.plasma.kconfig.kdeglobals = {
          General.ColorScheme = "BreezeDark";
          Icons.Theme = "Papirus-Dark";
          KDE.widgetStyle = "Breeze";
        };
      };
  };
}
