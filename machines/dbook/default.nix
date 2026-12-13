{ pkgs, ... }:

{
  imports = [ ./hardware-configuration.nix ../../modules/wallabag.nix ../../modules/vaultwarden.nix ../../modules/miniflux.nix ../../modules/homebridge.nix ];

  networking.hostName = "dbook";

  # Wallabag (read-it-later) runs here via oci-containers; see
  # modules/wallabag.nix for the container definitions migrated from the
  # old docker-compose stack.
  #
  # Vaultwarden (password server) runs here natively via services.vaultwarden;
  # see modules/vaultwarden.nix. Its admin-panel secret lives in
  # /var/lib/vaultwarden/admin.env on this host, not in the repo.
  #
  # Miniflux (RSS reader) runs here natively via services.miniflux with a
  # local PostgreSQL database; see modules/miniflux.nix. Its first-boot
  # admin credentials live in /var/lib/miniflux/admin.env on this host,
  # not in the repo.

  # SSH access from the framebook laptop; its key is authorized for
  # key/config transfers between machines on the LAN. Key-only auth — no
  # passwords, no keyboard-interactive prompts, no root login.
  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      # Only allow post-quantum hybrid key exchange. Clients without
      # ML-KEM or sntrup761 support (OpenSSH older than 9.0) cannot connect.
      KexAlgorithms = [
        "mlkem768x25519-sha256"
        "sntrup761x25519-sha512"
        "sntrup761x25519-sha512@openssh.com"
      ];
    };
  };

  users.users.kingscott.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPCvo9n8iKckTVwA+nARt2C9QDP+UHRY2f/UqFt+NOhy me@kingscott.ca"
  ];

  nixpkgs.config.permittedInsecurePackages = [
    "broadcom-sta-6.30.223.271-59-6.12.82"
  ];

  # The proprietary Broadcom `wl` driver can't change the card's MAC address,
  # so NetworkManager's MAC randomization only fails (logged as
  # "do-change-link: failure 23") and gives no privacy. Use the card's real
  # MAC for scanning and connections.
  #
  # (The Wi-Fi drops every ~11s that surfaced this were caused by Plasma's
  # powerdevil retrying an idle suspend that `systemd.targets.sleep` blocks;
  # fixed by setting AutoSuspendAction/LidAction=0 in ~/.config/powerdevilrc.)
  networking.networkmanager.wifi = {
    scanRandMacAddress = false;
    macAddress = "permanent";
  };

  # This box doubles as a self-hosted services machine (Wallabag, Vaultwarden,
  # Miniflux above), so it must stay reachable even with the lid closed. The
  # lid events are ignored, and the suspend/hibernate systemd targets are
  # disabled outright so nothing — logind, Plasma's powerdevil, a stray CLI
  # call — can put the machine to sleep. Note this also disables *manual*
  # suspend; unplug and power off instead when traveling.
  services.logind = {
    settings = {
      Login.HandleLidSwitch = "ignore";
      Login.HandleLidSwitchExternalPower = "ignore";
    };
  };
  systemd.targets.sleep.enable = false;

  # Pin the power profile to power-saver: this box runs self-hosted services
  # and stays plugged in with the lid closed, so performance headroom matters
  # less than low heat/fan noise. nixpkgs has no declarative option for the
  # profile, so a oneshot at boot sets it (power-profiles-daemon defaults to
  # balanced).
  #
  # Note powerprofilesctl is a thin DBus client — anything (including the user)
  # can switch the profile back at runtime; this just pins the boot default.
  systemd.services.set-power-profile = {
    description = "Set power profile to power-saver";
    wantedBy = [ "multi-user.target" ];
    after = [ "power-profiles-daemon.service" ];
    wants = [ "power-profiles-daemon.service" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.power-profiles-daemon}/bin/powerprofilesctl set power-saver";
    };
  };
}
