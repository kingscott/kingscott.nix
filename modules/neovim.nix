# Neovim with my config (github.com/kingscott/kingscott.nvim), shared by every
# machine.
{ pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    neovim
    # Used by the config to install plugins, parsers and language servers.
    fd
    gcc
    git
    gnumake
    go
    nodejs
    ripgrep
    tree-sitter
    unzip
  ];

  # Mason downloads prebuilt language servers, which need the standard Linux
  # dynamic loader.
  programs.nix-ld.enable = true;

  # Clones the config if ~/.config/nvim doesn't exist. It stays a normal git
  # checkout because lazy.nvim writes lazy-lock.json into it. Update it with
  # `git -C ~/.config/nvim pull`.
  systemd.services.nvim-config = {
    description = "Clone the Neovim config";
    wantedBy = [ "multi-user.target" ];
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    unitConfig.ConditionPathExists = "!/home/kingscott/.config/nvim";
    serviceConfig = {
      Type = "oneshot";
      User = "kingscott";
      ExecStart = "${pkgs.git}/bin/git clone https://github.com/kingscott/kingscott.nvim.git /home/kingscott/.config/nvim";
    };
  };
}
