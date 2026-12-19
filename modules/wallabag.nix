# Wallabag read-it-later app, run via Docker through the declarative
# oci-containers interface. This replaces the previous hand-written
# docker-compose.yaml stack (wallabag + redis) with generated systemd units.
#
# The containers and options below mirror that compose file; the wallabag
# image bundles its own nginx + php-fpm, so no local web server is needed.
#
# Data lives in the named docker volume "walla-data" (SQLite db at
# db/wallabag.sqlite inside it). If an old compose stack used a prefixed
# volume name (e.g. <project>_walla-data), copy or rename that volume to
# keep existing articles.
{
  config,
  lib,
  pkgs,
  ...
}:

{
  virtualisation.oci-containers = {
    backend = "docker"; # docker is enabled on newcrobuzon for Supernote

    containers = {
      wallabag = {
        image = "wallabag/wallabag";

        environment = {
          SYMFONY__ENV__DATABASE_DRIVER = "pdo_sqlite";
          # NOTE: the old compose file had SYMFONY__ENV__DATABASE__PATH (double
          # underscore), which the image never reads; the default data path was
          # used instead. The documented variable is DATABASE_PATH, pointing at
          # the same location.
          SYMFONY__ENV__DATABASE_PATH = "/var/www/wallabag/data/db/wallabag.sqlite";
          SYMFONY__ENV__DATABASE_NAME = "wallabag";
          SYMFONY__ENV__DATABASE_USER = "wallabag";
          SYMFONY__ENV__DATABASE_PASSWORD = "wallapass";
          SYMFONY__ENV__DATABASE_TABLE_PREFIX = "wallabag_";
          SYMFONY__ENV__MAILER_DSN = "smtp://127.0.0.1";
          SYMFONY__ENV__FROM_EMAIL = "me@kingscott.ca";
          SYMFONY__ENV__DOMAIN_NAME = "https://walla.u00dok.ca";
          SYMFONY__ENV__SERVER_NAME = "Scott's Wallabag";
        };

        ports = [ "8080:80" ];

        volumes = [ "walla-data:/var/www/wallabag/data" ];

        dependsOn = [ "redis" ];

        extraOptions = [
          "--health-cmd=curl -f http://localhost/ || exit 1"
          "--health-interval=30s"
          "--health-timeout=10s"
          "--health-retries=5"
          "--health-start-period=20s"
          # NOTE: do not add --restart here — oci-containers runs containers
          # with --rm, and docker rejects --rm + --restart. Container
          # lifecycle is owned by systemd instead (Restart=on-failure,
          # started on boot).
        ];
      };

      redis = {
        image = "redis:alpine";

        extraOptions = [
          "--health-cmd=redis-cli ping"
          "--health-interval=20s"
          "--health-timeout=3s"
        ];
      };
    };
  };

  # The compose stack published 8080 on all interfaces; keep the nixos
  # firewall open for it (docker's own iptables rules bypass this, but
  # declaring it here keeps intent visible).
  networking.firewall.allowedTCPPorts = [ 8080 ];
}
