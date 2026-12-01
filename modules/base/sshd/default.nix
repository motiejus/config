_: {
  config = {
    services.openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
        X11Forwarding = true;
      };
    };
    programs.mosh.enable = true;
    programs.ssh.hosts."git.jakstys.lt" = {
      order = 100;
      HostName = "fwminex.jakst.vpn";
      SendEnv = "GIT_DEFAULT_HASH";
    };
  };
}
