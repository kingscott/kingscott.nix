# Miniflux (RSS reader), run natively through services.miniflux — the
# module provisions a local PostgreSQL database (services.postgresql,
# database "miniflux" owned by the "miniflux" role over the unix socket)
# and runs the Go binary under a hardened systemd sandbox, same shape as
# vaultwarden.nix. No container needed.
#
# Data lives in /var/lib/postgresql/<version>/<name> (the default PGDATA),
# so it is covered by normal Postgres backups, not a StateDirectory.
#
# The previous instance's database (restored from
# ~/miniflux-backup.sql.gz, a pg_dump 18.3 plain dump) carries the real
# login, so the ADMIN_* credentials below are only a first-boot fallback
# used when the restored database is empty.
{
  config,
  lib,
  pkgs,
  ...
}:

{
  services.miniflux = {
    enable = true;

    # Reads ADMIN_USERNAME / ADMIN_PASSWORD as an EnvironmentFile. Kept
    # out of the world-readable Nix store, like vaultwarden's admin.env.
    adminCredentialsFile = "/var/lib/miniflux/admin.env";

    config = {
      # Listen on all interfaces, like vaultwarden's 8222, so the reverse
      # proxy / other LAN devices can reach it.
      LISTEN_ADDR = "0.0.0.0:8081";

      # Must match the public URL clients use, or saved article links and
      # the favicon origin come out wrong. Assumes the same DNS scheme as
      # walla.u00dok.ca — point rss.u00dok.ca at this machine's proxy and
      # adjust here if you pick a different name.
      #BASE_URL = "https://miniflux.u00dok.ca";

      # Required for the first start against the restored dump: it may be
      # from an older Miniflux version.
      RUN_MIGRATIONS = 1;

      # Poll feeds once a day. The default scheduler is round_robin, which
      # checks every feed every SCHEDULER_ROUND_ROBIN_MIN_INTERVAL (60
      # min); switch to entry_frequency so the bounds below apply. With
      # min and max both 1440 minutes, every feed is checked exactly
      # once per day (an HTTP TTL/Retry-After can only lengthen this).
      POLLING_SCHEDULER = "entry_frequency";
      SCHEDULER_ENTRY_FREQUENCY_MIN_INTERVAL = "1440";
      SCHEDULER_ENTRY_FREQUENCY_MAX_INTERVAL = "1440";

      # Only effective when the users table is empty (fresh database);
      # harmless once the restored dump's own admin user exists.
      CREATE_ADMIN = 1;
    };
  };

  # createDatabaseLocally (the module default) provisions the miniflux
  # database and role; pin the server major to match the dump so psql
  # understands its \restrict guard and the on-disk format is native.
  services.postgresql = {
    enable = true;
    package = pkgs.postgresql_18;
    # Postgres only; miniflux reaches it over /run/postgresql.
    settings.port = 5432;
  };

  # Unlike the docker-based wallabag (whose iptables rules bypass
  # nftables), miniflux is a native process, so this rule is what
  # actually exposes the port to the LAN / proxy.
  networking.firewall.allowedTCPPorts = [ 8081 ];
}
