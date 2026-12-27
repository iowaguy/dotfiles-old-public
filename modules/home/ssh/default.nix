{ pkgs, config, pkgsUnstable, ... }:

let
  dag = config.lib.dag;
in {
  services.ssh-agent.enable = true;
  programs.ssh = {
    package = pkgsUnstable.openssh;

    enableDefaultConfig = false;
    enable = true;
    settings = {
      "*" = {
        setEnv = ''
            TERM=xterm-256color
        '';
        serverAliveInterval = 240;
        KexAlgorithms = "^mlkem768x25519-sha256";

      };
      "pi.hole" = {
        hostname = "pi.hole";
        user = "ben";
      };
      "acadia" = {
        hostname = "acadia";
        user = "ben";
      };
      # "acadia" = {
      #   hostname = "acadia-wg-tunnel";
      #   user = "ben";
      # };
      "login-achtung" = {
        forwardAgent = true;
        hostname = "achtung.ccs.neu.edu";
        user = "bweintraub";
      };
      "zion*" = dag.entryAfter [ "login-achtung" ] {
        proxyJump = "login-achtung";
        user = "bweintraub";
        forwardAgent = true;
      };
      "achtung*" = dag.entryAfter [ "login-achtung" ] {
        proxyJump = "login-achtung";
        user = "bweintraub";
        forwardAgent = true;
      };
      "khoury-login" = {
        hostname = "login.khoury.northeastern.edu";
        user = "benweintraub";
      };
    };
  };
}
