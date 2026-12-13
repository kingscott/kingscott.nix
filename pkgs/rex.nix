{ lib, stdenv, fetchurl, autoPatchelfHook }:

# Prebuilt binary from Superlogical. The binary links against glibc only
# (libc, libresolv, libpthread, libdl, librt), so autoPatchelfHook is enough
# to point it at the Nix glibc instead of /lib64/ld-linux-x86-64.so.2.
#
# The upstream URL is a moving "latest" link: when they ship a new build the
# hash below stops matching and the build fails. Refresh it with
#   nix hash convert --hash-algo sha256 $(nix-prefetch-url <url>)
stdenv.mkDerivation {
  pname = "rex";
  version = "1.0.1";

  src = fetchurl {
    url = "https://blob.superlogical.com/download/rex/stable/latest/rex-linux-amd64.tar.gz";
    hash = "sha256-XtvQI+g3uIzDdrVHrAyECAkZMLphy5QeW0KdoeIqGaw=";
  };

  sourceRoot = ".";

  nativeBuildInputs = [ autoPatchelfHook ];

  installPhase = ''
    runHook preInstall
    install -Dm755 rex $out/bin/rex
    runHook postInstall
  '';

  meta = {
    description = "Rex server";
    homepage = "https://superlogical.com";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    mainProgram = "rex";
  };
}
