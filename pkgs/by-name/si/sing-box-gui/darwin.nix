{
  lib,
  pname,
  meta,
  stdenvNoCC,
  fetchurl,
  xar,
  pbzx,
  cpio,
  nix-update-script,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  inherit pname;
  version = "1.14.11";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchurl {
    url = "https://github.com/SagerNet/sing-box/releases/download/v${finalAttrs.version}/SFM-${finalAttrs.version}-Apple.pkg";
    hash = "sha256-keN6r73LtZHDi0UOgHiVqkWIMpu8DsQpIkQFDZ1L258=";
  };

  nativeBuildInputs = [
    xar
    pbzx
    cpio
  ];

  unpackPhase = ''
    runHook preUnpack
    xar -xf "$src"
    pbzx -n component-arm64.pkg/Payload | cpio -id
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications"
    mv SFM.app "$out/Applications/"
    runHook postInstall
  '';

  # The network system extension and its host app must retain the vendor signatures.
  dontFixup = true;

  passthru.updateScript = nix-update-script { };

  meta = meta // {
    description = "Official sing-box client for macOS (SFM)";
    longDescription = ''
      SFM manages local and remote sing-box profiles on macOS 13 or later.
      To activate its network system extension, copy SFM.app to /Applications
      and launch it from there rather than through a symlink to the Nix store.
    '';
    homepage = "https://sing-box.sagernet.org/clients/apple/";
    changelog = "https://github.com/SagerNet/sing-box/releases/tag/v${finalAttrs.version}";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "aarch64-darwin" ];
  };
})
