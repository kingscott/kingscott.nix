# Rex server (Superlogical), shared by every machine. The package is unfree:
# dbook allows all unfree packages, newcrobuzon allows it by name.
{ pkgs, ... }:

{
  environment.systemPackages = [ (pkgs.callPackage ../pkgs/rex.nix { }) ];
}
