# Placeholder so the flake evaluates before the install. The installer
# replaces it with the output of `nixos-generate-config --show-hardware-config`,
# and that version gets committed after first boot.
{ config, lib, modulesPath, ... }:

{
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

  boot.initrd.availableKernelModules = [ "nvme" "xhci_pci" "ahci" "usbhid" "sd_mod" ];
  boot.kernelModules = [ "kvm-amd" ];

  fileSystems."/" = { device = "flash/root"; fsType = "zfs"; };
  fileSystems."/nix" = { device = "flash/nix"; fsType = "zfs"; };
  fileSystems."/var" = { device = "flash/var"; fsType = "zfs"; };
  fileSystems."/home" = { device = "flash/home"; fsType = "zfs"; };
  fileSystems."/boot" = {
    device = "/dev/disk/by-label/BOOT";
    fsType = "vfat";
    options = [ "fmask=0077" "dmask=0077" ];
  };

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.amd.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
}
