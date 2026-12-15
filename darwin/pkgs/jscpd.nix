# jscpd at the exact version the standards' must_run names (E m/100912).
# A gate's clone count depends on jscpd's version (348 clones under 5.0.14, 364
# under 5.4.0), so it moves only by a commit someone reads, never by a Homebrew
# upgrade on a switch (12-14 ~17:48Z: 5.0 -> 5.4 stopped every Substrate gate).
# jscpd 5.x ships a native binary per platform; this takes npm's darwin-arm64 one.
# To move it: change version and hash together (nix hash file --sri on the .tgz).
{ stdenvNoCC, fetchurl, lib }:

stdenvNoCC.mkDerivation rec {
  pname = "jscpd";
  version = "5.4.0";

  src = fetchurl {
    url = "https://registry.npmjs.org/jscpd-darwin-arm64/-/jscpd-darwin-arm64-${version}.tgz";
    hash = "sha256-vipJGpVQ3vz0GG0AEkj0MySP2+bTn3/ZxJiJMDKyhZc=";
  };

  dontBuild = true;
  installPhase = ''
    runHook preInstall
    install -Dm755 bin/jscpd $out/bin/jscpd
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    $out/bin/jscpd --version | grep -qx "jscpd ${version}"
  '';

  meta = {
    description = "Copy/paste detector, pinned for the standards' gates";
    homepage = "https://github.com/kucherenko/jscpd";
    license = lib.licenses.mit;
    platforms = [ "aarch64-darwin" ];
    mainProgram = "jscpd";
  };
}
