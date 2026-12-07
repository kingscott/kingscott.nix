# `mnx` rebuilds the machine it runs on, shared by every machine.
{ config, ... }:

{
  environment.shellAliases.mnx = "sudo nixos-rebuild switch --flake /etc/nixos#${config.networking.hostName} --impure";
}
