# Homebridge (HomeKit bridge) running as a system service via the official
# NixOS module. Web UI on port 8581, HomeKit bridge on 51826; openFirewall
# opens both plus mDNS (5353) so iPhones can discover and pair.
#
# Plugins are installed through the web UI (npm runs inside the service).
# The Miele Connect plugin (homebridge-miele-connect) needs clientID and
# clientSecret from https://www.miele.com/developer/ — enter them in the
# plugin settings in the UI, then use its OAuth pairing card.
{ ... }: {
  services.homebridge = {
    enable = true;
    openFirewall = true;
  };
}
