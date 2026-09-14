# Vaultwarden (self-hosted Bitwarden-compatible password server), run
# natively through services.vaultwarden with its default SQLite backend —
# no container needed, the NixOS module ships hardened systemd sandboxing
# and a built-in backup unit.
#
# Data lives in /var/lib/vaultwarden (systemd StateDirectory, mode 0700).
# The module's backup-vaultwarden.service dumps the SQLite db and
# attachments into /var/backup/vaultwarden daily at 23:00.
#
# The admin panel at /admin is gated by ADMIN_TOKEN, kept out of the
# world-readable Nix store in /var/lib/vaultwarden/admin.env.
{
  config,
  lib,
  pkgs,
  ...
}:

{
  services.vaultwarden = {
    enable = true;
    dbBackend = "sqlite";

    # Daily backup of the database + attachments. Requires the sqlite
    # backend (asserted by the module) and a dir outside the data dir —
    # the module rejects anything under /var/lib/vaultwarden.
    backupDir = "/var/backup/vaultwarden";

    config = {
      # Listen on all interfaces, like wallabag's 8080, so the reverse
      # proxy / other LAN devices can reach it.
      ROCKET_ADDRESS = "0.0.0.0";
      ROCKET_PORT = 8222;

      # Must match the public URL clients use (browser extension, mobile
      # app) or the server is rejected as misconfigured. Assumes the same
      # DNS scheme as walla.u00dok.ca — point vault.u00dok.ca at this
      # machine's proxy and adjust here if you pick a different name.
      DOMAIN = "https://vault.u00dok.ca";

      # Left on so the first account can be created. Flip to false and
      # rebuild once yours exists — the server is reachable from the
      # internet through the proxy.
      SIGNUPS_ALLOWED = true;

      ROCKET_LOG = "critical";
    };

    # ADMIN_TOKEN (admin-panel secret) comes from this file rather than
    # the Nix store. Vaultwarden accepts a plain token but warns; to
    # upgrade to an argon2 PHC hash, run `vaultwarden hash` (from
    # pkgs.vaultwarden) and paste the result as the file's value.
    environmentFile = [ "/var/lib/vaultwarden/admin.env" ];
  };

  # Unlike the docker-based wallabag (whose iptables rules bypass nftables),
  # vaultwarden is a native process, so this rule is what actually exposes
  # the port to the LAN / proxy.
  networking.firewall.allowedTCPPorts = [ 8222 ];
}
