# newcrobuzon: home server (Threadripper 2950X, 32 GB). Headless. The only
# module it shares with the laptops is modules/neovim.nix.
#
# Disks:
#   WD SN770 NVMe     pool "flash": the system (root, nix, var, home) and app data
#   Samsung 860 EVO   pool "roon": the Roon music library
#   LSI HBA disks     pool "storage0": media, imported from the old TrueNAS VM
#   ADATA SX930       the old Proxmox install, kept as a way back. Holds a copy
#                     of the old NVMe pool as a file in Proxmox's root.
#
# /etc/nixos on newcrobuzon is a clone of this repo. To update:
#   sudo git -C /etc/nixos pull && sudo nixos-rebuild switch
{ lib, pkgs, ... }:

let
  # Runs a service inside the Mullvad namespace (see below), with Mullvad's DNS.
  inMullvad = {
    requires = [ "wireguard-mullvad.service" ];
    after = [ "wireguard-mullvad.service" ];
    serviceConfig = {
      NetworkNamespacePath = "/run/netns/mullvad";
      BindReadOnlyPaths = [ "/etc/netns/mullvad/resolv.conf:/etc/resolv.conf" ];
      # nscd answers lookups from the host's network, outside the tunnel.
      InaccessiblePaths = [ "-/run/nscd" ];
    };
  };
in
{
  imports = [ ./hardware-configuration.nix ];

  networking.hostName = "newcrobuzon";
  # Same host ID as the old Proxmox install, so the roon pool imports without
  # -f. The installer exports flash before the first boot.
  networking.hostId = "ed1d4873";

  # Rebuilds this machine. Pull first: sudo git -C /etc/nixos pull
  environment.shellAliases.mnx = "sudo nixos-rebuild switch --flake /etc/nixos#newcrobuzon";

  # DHCP. The UniFi gateway reserves 192.168.5.100 for this machine.

  # Unfree packages, allowed by name.
  nixpkgs.config.allowUnfreePredicate = pkg:
    builtins.elem (lib.getName pkg) [
      "claude-code"
      "nvidia-kernel-modules"
      "nvidia-x11"
      "rex"
      "roon-server"
    ];

  # GTX 1060 (Pascal), for Jellyfin's hardware transcoding. 580 is the last
  # driver series for Pascal, and the open kernel modules don't support it.
  # Listing the driver here doesn't start an X server.
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.graphics.enable = true;
  hardware.nvidia = {
    branch = "legacy_580";
    open = false;
    nvidiaSettings = false;
  };

  # Runs as kingscott: the music in /music and the backups in
  # /home/kingscott/RoonBackups belong to kingscott.
  services.roon-server = {
    enable = true;
    openFirewall = true;
    user = "kingscott";
    group = "users";
    # Roon can't update itself from the Nix store, and Roon ARC refuses an old
    # server. Remove this once nixpkgs has 2.75.1727 or newer.
    package = pkgs.roon-server.overrideAttrs {
      version = "2.75.1727";
      src = pkgs.fetchurl {
        url = "https://download.roonlabs.com/updates/production/RoonServer_linuxx64_207501727.tar.bz2";
        hash = "sha256-8ZAKUAkoVPwfErikKJrAcMDvLlsSI/Yse/Ae5WpW3Xo=";
      };
    };
  };
  networking.firewall.allowedTCPPorts = [
    53 # AdGuard DNS
    55000 # Roon ARC (remote access). The router forwards this port here.
  ];
  # Accept everything from the LAN. Sonos and AirPlay speakers connect back to
  # Roon on random ports, so no fixed list of ports covers them. Traffic from
  # outside still only reaches the ports the router forwards.
  networking.firewall.extraCommands = ''
    iptables -A nixos-fw -s 192.168.4.0/22 -j nixos-fw-accept
  '';

  # Jellyfin, with the data from the old LXC in /var/lib/jellyfin. Its own
  # encoding.xml already picks NVENC. The module's hardwareAcceleration option
  # isn't used: it limits the service to one device, and NVENC needs
  # /dev/nvidia0, /dev/nvidiactl and /dev/nvidia-uvm.
  services.jellyfin = {
    enable = true;
    openFirewall = true;
  };
  # New files in /lightbox aren't readable by others (default ACL), so Jellyfin
  # reads the media through the users group.
  users.users.jellyfin.extraGroups = [ "users" ];

  # AdGuard Home, with the config and data from the old LXC in
  # /var/lib/private/AdGuardHome. Changes made in its web UI are kept; only the
  # UI address below is set here, since Caddy takes port 80.
  services.adguardhome = {
    enable = true;
    openFirewall = true;
    settings.http.address = "0.0.0.0:3000";
    # Answer DNS only for the server itself, the LAN and the tailnet, even if
    # port 53 is ever forwarded from the internet.
    settings.dns.allowed_clients = [
      "127.0.0.1"
      "::1"
      "192.168.4.0/22"
      "100.64.0.0/10"
      "fd7a:115c:a1e0::/48"
    ];
  };
  networking.firewall.allowedUDPPorts = [ 53 ];

  # Mullvad over WireGuard, in its own network namespace. qBittorrent and
  # prowlarr run inside it, so the tunnel is their only way out: if it drops,
  # they have no internet. The namespace also has a veth pair to the host
  # (host 10.200.0.1, namespace 10.200.0.2), which only reaches the host.
  # The private key is a root-only file, not in this repo.
  networking.wireguard.interfaces.mullvad = {
    interfaceNamespace = "mullvad";
    ips = [ "10.70.238.99/32" ];
    privateKeyFile = "/etc/wireguard/mullvad.key";
    peers = [
      {
        name = "ca-tor-wg-204";
        publicKey = "APcoI2H2zdWIMdVYXslcJm4zzgePc4PESsDHgkm0UnQ=";
        endpoint = "23.234.85.127:51820";
        allowedIPs = [ "0.0.0.0/0" ];
      }
    ];
  };
  # Mullvad's DNS server, only reachable through the tunnel.
  environment.etc."netns/mullvad/resolv.conf".text = "nameserver 10.64.0.1\n";
  systemd.services.netns-mullvad = {
    description = "Network namespace for Mullvad";
    before = [ "wireguard-mullvad.service" ];
    path = [ pkgs.iproute2 ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      ip netns add mullvad
      ip -n mullvad link set lo up
      ip link add veth-mullvad type veth peer name veth0 netns mullvad
      ip addr add 10.200.0.1/30 dev veth-mullvad
      ip link set veth-mullvad up
      ip -n mullvad addr add 10.200.0.2/30 dev veth0
      ip -n mullvad link set veth0 up
    '';
    postStop = ''
      ip link del veth-mullvad || true
      ip netns del mullvad || true
    '';
  };
  systemd.services.wireguard-mullvad = {
    requires = [ "netns-mullvad.service" ];
    after = [ "netns-mullvad.service" ];
  };
  systemd.services.qbittorrent = inMullvad;
  systemd.services.prowlarr = inMullvad;
  # prowlarr reaches sonarr and radarr over the veth.
  networking.firewall.interfaces.veth-mullvad.allowedTCPPorts = [ 7878 8989 ];
  networking.dhcpcd.denyInterfaces = [ "veth-mullvad" ];

  # Media apps, with their data from the old Docker setup. qBittorrent, sonarr
  # and radarr run as kingscott, as the containers did. All of them see
  # /lightbox at the same path as before.
  services.qbittorrent = {
    enable = true;
    user = "kingscott";
    group = "users";
    webuiPort = 9091;
    torrentingPort = 6881;
  };
  services.prowlarr.enable = true;
  services.sonarr = {
    enable = true;
    openFirewall = true;
    user = "kingscott";
    group = "users";
  };
  services.radarr = {
    enable = true;
    openFirewall = true;
    user = "kingscott";
    group = "users";
  };

  # Mealie, with the SQLite database and files from the old Docker volume in
  # /var/lib/private/mealie. Same port as before.
  services.mealie = {
    enable = true;
    port = 9925;
    openFirewall = true;
    settings = {
      ALLOW_SIGNUP = "false";
      BASE_URL = "https://mealie.u00dok.ca";
    };
  };

  # BookOrbit, with its database restored from the old container's dump and its
  # files in /var/lib/bookorbit. The database stores the container's paths, so
  # the service still sees its data at /data and the books at /books. The
  # secrets from the old .env are in a root-only file, not in this repo.
  services.bookorbit = {
    enable = true;
    openFirewall = true;
    environment = {
      PORT = 3889;
      APP_DATA_PATH = "/data";
      APP_URL = "http://192.168.5.100:3889";
    };
    environmentFile = "/etc/bookorbit/secrets.env";
  };
  systemd.services.bookorbit.serviceConfig.BindPaths = [
    "/var/lib/bookorbit:/data"
    "/var/lib/bookorbit/books:/books"
  ];
  systemd.services.bookorbit-migrate.serviceConfig.BindPaths = [ "/var/lib/bookorbit:/data" ];

  # Supernote's private cloud, the one app left in Docker. The compose file is
  # supernote/docker-compose.yml. Its passwords are in /etc/supernote/supernote.env
  # (root only, not in this repo) and its data in /docker/supernote.
  virtualisation.docker.enable = true;
  systemd.services.supernote =
    let
      compose = "${pkgs.docker}/bin/docker compose --project-name supernote --file ${./supernote/docker-compose.yml} --env-file /etc/supernote/supernote.env";
    in
    {
      description = "Supernote private cloud (Docker Compose)";
      requires = [ "docker.service" ];
      after = [ "docker.service" "network-online.target" ];
      wants = [ "network-online.target" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${compose} up -d";
        ExecStop = "${compose} down";
      };
    };

  # Reverse proxy for the u00dok.ca sites. The names point at the Tailscale
  # address (walla goes through Cloudflare's proxy), so certificates use the
  # Cloudflare DNS challenge. The token is in a root-only file, not in this repo,
  # shared with cloudflare-ddns.
  services.caddy = {
    enable = true;
    openFirewall = true;
    package = pkgs.caddy.withPlugins {
      plugins = [ "github.com/caddy-dns/cloudflare@v0.2.4" ];
      hash = "sha256-rpvV/CHi6aqTqJbMtoSDuOUIENkhOdXwbOiXtOkJEmw=";
    };
    environmentFile = "/etc/cloudflare/api-token.env";
    # Outbound DNS from this network is redirected to Google's resolver, so
    # Caddy can't see its challenge records at Cloudflare. It waits a fixed
    # time instead of checking; Let's Encrypt checks from its own network.
    extraConfig = ''
      (cloudflare) {
        tls {
          dns cloudflare {env.CLOUDFLARE_API_TOKEN}
          propagation_delay 30s
          propagation_timeout -1
        }
      }
      # For sites meant only for Tailscale and the LAN. Their names point at the
      # Tailscale address, but the router forwards 443 here for the public
      # sites, so anyone can reach them through the home IP. Comes first, since
      # Caddy picks the first matching handle block.
      (private) {
        @outside not remote_ip 100.64.0.0/10 fd7a:115c:a1e0::/48 192.168.4.0/22
        handle @outside {
          abort
        }
      }
      # Same, but over Tailscale only Scott's devices: scanelle-apple-tv,
      # scotts-iphone, scotts-ipad-pro, framebook, dbook and newcrobuzon. Other
      # people's devices on the tailnet only get Jellyfin.
      (scott) {
        @outside not remote_ip 100.103.176.35 100.91.113.67 100.123.8.42 100.119.212.45 100.92.129.128 100.69.6.50 192.168.4.0/22
        handle @outside {
          abort
        }
      }
    '';
    virtualHosts = lib.mapAttrs (_: config: { extraConfig = "import cloudflare\n" + config; }) {
      "adguard.u00dok.ca" = "import scott\nreverse_proxy 127.0.0.1:3000";
      "bo.u00dok.ca" = "import scott\nreverse_proxy 127.0.0.1:3889";
      "dl.u00dok.ca" = "import scott\nreverse_proxy 10.200.0.2:9091";
      "mealie.u00dok.ca" = "reverse_proxy 127.0.0.1:9925";
      "sn.u00dok.ca" = "import scott\nreverse_proxy 127.0.0.1:19072";
      "miniflux.u00dok.ca" = "reverse_proxy 192.168.4.36:8081";
      "vw.u00dok.ca" = "reverse_proxy 192.168.4.36:8222";
      "walla.u00dok.ca" = "reverse_proxy 192.168.4.36:8080";
      # sonarr and radarr under their URL bases, prowlarr for the rest.
      "r.u00dok.ca" = ''
        import scott
        handle /sonarr* {
          reverse_proxy 127.0.0.1:8989
        }
        handle /radarr* {
          reverse_proxy 127.0.0.1:7878
        }
        handle {
          reverse_proxy 10.200.0.2:9696
        }
      '';
      # No buffering, for video streams.
      "stream.u00dok.ca" = ''
        import private
        reverse_proxy 127.0.0.1:8096 {
          flush_interval -1
        }
      '';
    };
  };

  # Keeps walla.u00dok.ca pointed at the home IP, through Cloudflare's proxy.
  services.cloudflare-ddns = {
    enable = true;
    credentialsFile = "/etc/cloudflare/api-token.env";
    domains = [ "walla.u00dok.ca" ];
    proxied = "true";
    provider.ipv6 = "none";
  };

  # File shares, as on the old sansscreen container. Everything written through
  # a share belongs to kingscott:users. The Samba password came over in
  # /var/lib/samba/private/passdb.tdb.
  services.samba =
    let
      share = path: {
        inherit path;
        "force user" = "kingscott";
        "force group" = "users";
        "create mask" = "0774";
        "force create mode" = "0774";
        "directory mask" = "0775";
        "force directory mode" = "0775";
        browseable = "yes";
        writable = "yes";
        "guest ok" = "no";
      };
    in
    {
      enable = true;
      openFirewall = true;
      settings = {
        global = {
          "server string" = "newcrobuzon";
          workgroup = "WORKGROUP";
          security = "user";
          "map to guest" = "Bad User";
          "name resolve order" = "bcast host";
          "hosts allow" = "192.168.4.0/22 127.0.0.1";
          "hosts deny" = "0.0.0.0/0";
        };
        lightbox = share "/lightbox";
        music = share "/music";
        docker = share "/docker";
      };
    };
  # Lets Windows find the shares under Network.
  services.samba-wsdd = {
    enable = true;
    openFirewall = true;
  };

  services.tailscale = {
    enable = true;
    openFirewall = true;
  };

  boot.loader = {
    efi.canTouchEfiVariables = true;
    systemd-boot = {
      enable = true;
      configurationLimit = 10;
    };
  };

  # Media pools, imported at boot. Mount points are ZFS properties:
  #   storage0/lightbox        /lightbox
  #   roon/subvol-103-disk-0   /music
  # Neither pool gets `zpool upgrade`, so TrueNAS and Proxmox can still use them.
  boot.zfs.extraPools = [ "roon" "storage0" ];
  boot.supportedFilesystems = [ "zfs" ];
  services.zfs.autoScrub.enable = true;
  services.zfs.trim.enable = true;
  zramSwap.enable = true;

  time.timeZone = "America/Toronto";
  i18n.defaultLocale = "en_CA.UTF-8";

  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nix.settings.auto-optimise-store = true;
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };

  # newcrobuzon.local on the LAN. modules/avahi.nix uses option names that 26.11
  # renamed, so this host sets its own.
  services.avahi = {
    enable = true;
    nssmdns4 = true;
    openFirewall = true;
    settings.publish = {
      disable-publishing = false;
      publish-addresses = true;
      publish-workstation = true;
    };
  };

  services.openssh = {
    enable = true;
    openFirewall = true;
    settings = {
      PasswordAuthentication = false;
      # Keyboard-interactive login asks for the same Unix password through PAM.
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

  users.users.kingscott = {
    isNormalUser = true;
    description = "Scott King";
    extraGroups = [ "wheel" ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPCvo9n8iKckTVwA+nARt2C9QDP+UHRY2f/UqFt+NOhy"
    ];
  };

  environment.systemPackages = with pkgs; [
    # Finds the NVIDIA library in /run/opengl-driver, so btop shows the GPU.
    (btop.override { cudaSupport = true; })
    claude-code
    git
    pciutils
    rsync
    smartmontools
    usbutils
    vim
  ];

  system.stateVersion = "26.11";
}
