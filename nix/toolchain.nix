{pkgs}: let
  platform = builtins.replaceStrings ["darwin"] ["macos"] pkgs.stdenv.hostPlatform.system;
  zigVersion = "0.17.1";
  zlsVersion = "0.17.0";
  zigHashes = {
    x86_64-linux = "3581863e3cbcfd0fce0efc682ce7e9e93da96668a977791d356a26d2a7e9b17a";
    aarch64-linux = "a1546d5646eb184437918d6635ca6b762a0e889eac09cef720ee7a1ed3fe7795";
    x86_64-macos = "9af07b20319fbd0c92ee46ad23e81d6a782b1aaea2cfb8dcbff35f1d2c7ddbb7";
    aarch64-macos = "75f1bc7a1e9852f17ec9a0c1895f767c4ec56d46bc8a834920eece1d0359dd8d";
  };
  zlsHashes = {
    x86_64-linux = "dfa4514e1868803fdf2ae56832c88b9d400094d70ea6bb136b57bcc91af10258";
    aarch64-linux = "0d314f3cab30da770328e1b8c84ab89bb308e56dbc26a85ac82429ff02b44873";
    x86_64-macos = "0801481ebf0027620db6729968c069401c7b80f376d35f9f91f480d72c393523";
    aarch64-macos = "2e451358b4f7e2d4b1fccb65db177dbb321c5a98e95f67e09aa72d6ecfb39d20";
  };
in {
  zig = pkgs.stdenvNoCC.mkDerivation {
    pname = "zig";
    version = zigVersion;
    src = pkgs.fetchurl {
      url = "https://ziglang.org/download/${zigVersion}/zig-${platform}-${zigVersion}.tar.xz";
      sha256 = zigHashes.${platform};
    };
    dontBuild = true;
    dontFixup = true;
    installPhase = ''
      install -Dm755 zig "$out/bin/zig"
      cp -r lib "$out/lib"
      substituteInPlace "$out/lib/std/zig/system.zig" \
        --replace "/usr/bin/env" "${pkgs.lib.getExe' pkgs.coreutils "env"}"
    '';
    meta.mainProgram = "zig";
  };
  zls = pkgs.stdenvNoCC.mkDerivation {
    pname = "zls";
    version = zlsVersion;
    src = pkgs.fetchurl {
      url = "https://github.com/zigtools/zls/releases/download/${zlsVersion}/zls-${platform}.tar.xz";
      sha256 = zlsHashes.${platform};
    };
    sourceRoot = ".";
    dontBuild = true;
    dontFixup = true;
    installPhase = ''
      install -Dm755 zls "$out/bin/zls"
    '';
    meta.mainProgram = "zls";
  };
}
