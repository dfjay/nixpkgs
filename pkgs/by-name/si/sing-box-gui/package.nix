{
  lib,
  stdenvNoCC,
  callPackage,
}:

callPackage (if stdenvNoCC.hostPlatform.isDarwin then ./darwin.nix else ./linux.nix) {
  pname = "sing-box-gui";
  meta = {
    license = lib.licenses.gpl3Plus;
    maintainers = with lib.maintainers; [ dfjay ];
  };
}
