{
  lib,
  pname,
  meta,
  stdenvNoCC,
  fetchFromGitHub,
  fetchPnpmDeps,
  pnpm_11,
  pnpmConfigHook,
  nodejs_26,
  rustPlatform,
  sing-box,
  electron_43,
  makeBinaryWrapper,
  wrapGAppsHook3,
  glib,
  gtk3,
  gtk4,
  gsettings-desktop-schemas,
  makeDesktopItem,
  copyDesktopItems,
  systemd,
  xdg-utils,
  nixosTests,
}:
let
  inherit (sing-box) version;
  inherit (stdenvNoCC.hostPlatform.node) arch;
  pnpm = pnpm_11;

  # Use the clients/desktop submodule revision from the corresponding sing-box release.
  src = fetchFromGitHub {
    owner = "SagerNet";
    repo = "sing-box-for-desktop";
    rev = "ef88e35729038694956240674e74eaa2c3d039ba";
    fetchSubmodules = true;
    hash = "sha256-2bjdwPIJj5gNSAu8vaZ5tM93b74beKpI4cE6RFtDbbI=";
  };

  # The desktop service uses the same build tags and Cronet setup as the CLI.
  daemon = sing-box.overrideAttrs {
    pname = "sing-box-daemon";
    inherit (sing-box) goModules;
    subPackages = [ "experimental/boxdd" ];
    postInstall = ''
      mv "$out/bin/boxdd" "$out/bin/sing-box-daemon"
    '';
  };

  waylandMenu = rustPlatform.buildRustPackage {
    pname = "sfl-wayland-menu";
    inherit version src;
    sourceRoot = "${src.name}/native/wayland-menu";
    cargoDepsName = "sfl-wayland-menu";
    cargoHash = "sha256-9nD8v9IjSPyWXL4cGodqGNwYg5SVt2NGf2E8dwh6Nc8=";
  };
in
stdenvNoCC.mkDerivation {
  inherit pname version src;

  __structuredAttrs = true;
  strictDeps = true;

  nativeBuildInputs = [
    nodejs_26
    pnpm
    pnpmConfigHook
    makeBinaryWrapper
    wrapGAppsHook3
    copyDesktopItems
  ];

  # Match the GSettings environment of the nixpkgs Electron wrapper.
  buildInputs = [
    glib
    gtk3
    gtk4
    gsettings-desktop-schemas
  ];

  dontWrapGApps = true;
  # Keep the RPATHs for libraries Electron loads at runtime.
  dontPatchELF = true;
  outputChecks.out.disallowedReferences = [ nodejs_26 ];

  pnpmDeps = fetchPnpmDeps {
    pname = "sfl";
    inherit version src pnpm;
    fetcherVersion = 5;
    hash = "sha256-sTDMh6+Jy8z6q5sluxLaqGbH951USIW8UNEdAkfcw8o=";
  };

  dashboardPnpmDeps = fetchPnpmDeps {
    pname = "sfl-dashboard";
    inherit version src pnpm;
    sourceRoot = "${src.name}/dashboard";
    fetcherVersion = 5;
    hash = "sha256-uQ8F9ABji0TEiavGRCnkO0cSWiZ0oV66xlOx7x9idEw=";
  };

  postPatch = ''
    # Autostart the wrapper from the current profile, not a particular store path.
    substituteInPlace src/main/loginItem.ts --replace-fail 'app.getPath("exe")' '"sfl"'
    ln -s ${sing-box.src} ../sing-box
  '';

  preConfigure = ''
    if [[ $(node -p 'require("./version.json").version') != "$version" ]]; then
      echo "Update sing-box-gui to the clients/desktop revision of sing-box v$version" >&2
      exit 1
    fi
    pnpmDeps=$dashboardPnpmDeps pnpmRoot=dashboard pnpmConfigHook
  '';

  buildPhase = ''
    runHook preBuild

    pnpm -C dashboard run generate
    pnpm run generate
    pnpm run build

    # The hexy CLI is unused by dbus-next and its shebang would pull in Node.js.
    rm node_modules/.pnpm/hexy@*/node_modules/hexy/bin/hexy_cmd.js

    # Service repair invokes systemctl via pkexec, which resets PATH.
    makeBinaryWrapper ${daemon}/bin/sing-box-daemon bin/sing-box-daemon \
      --prefix PATH : ${lib.makeBinPath [ systemd ]}
    install -Dm755 ${waylandMenu}/lib/libwayland_menu.so bin/linux/${arch}/wayland_menu.node

    # electron-builder needs a writable copy to set the upstream Electron fuses.
    cp -r ${electron_43.dist} electron-dist
    chmod -R u+w electron-dist
    rm electron-dist/resources/default_app.asar
    pnpm exec electron-builder --linux dir:${arch} --publish never \
      --config electron-builder.yml \
      -c.extraMetadata.version="$version" \
      -c.electronDist=electron-dist \
      -c.electronVersion=${electron_43.version} \
      -c.npmRebuild=false

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/lib"
    mv release/linux-*unpacked "$out/lib/sfl"

    substituteInPlace build/sing-box-daemon.service \
      --replace-fail /opt/sing-box/resources/daemon ${daemon}/bin
    install -Dm644 build/sing-box-daemon.service -t "$out/lib/systemd/system"
    install -Dm644 build/io.nekohasekai.sfl.policy -t "$out/share/polkit-1/actions"
    install -Dm644 build/io.nekohasekai.sfl.metainfo.xml -t "$out/share/metainfo"
    install -Dm644 ${./sing-box-profile.xml} "$out/share/mime/packages/sing-box-profile.xml"
    for size in 512x512 1024x1024; do
      install -Dm644 "resources/icons/$size.png" "$out/share/icons/hicolor/$size/apps/sing-box.png"
    done

    runHook postInstall
  '';

  postFixup = ''
    makeBinaryWrapper "$out/lib/sfl/sing-box" "$out/bin/sfl" \
      "''${gappsWrapperArgs[@]}" \
      --set CHROME_DEVEL_SANDBOX "$out/lib/sfl/chrome-sandbox" \
      --suffix PATH : ${lib.makeBinPath [ xdg-utils ]}
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "sing-box";
      desktopName = "sing-box";
      exec = "sfl %U";
      icon = "sing-box";
      startupWMClass = "sing-box";
      categories = [ "Network" ];
      mimeTypes = [
        "x-scheme-handler/sing-box"
        "application/x-sing-box-profile"
      ];
    })
  ];

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck

    resources="$out/lib/sfl/resources"
    test -x "$out/bin/sfl"
    node -e '
      const { extractFile } = require("@electron/asar");
      const [archive, version] = process.argv.slice(1);
      const manifest = JSON.parse(extractFile(archive, "package.json"));
      require("node:assert/strict").equal(manifest.version, version);
    ' "$resources/app.asar" "$version"
    "$resources/daemon/sing-box-daemon" version | grep -Fx "sing-box-daemon version $version"
    node -e "require('$resources/native/wayland_menu.node')"

    runHook postInstallCheck
  '';

  passthru.tests = { inherit (nixosTests) sing-box-gui; };

  meta = meta // {
    description = "Official sing-box client for Linux (SFL)";
    homepage = "https://sing-box.sagernet.org/clients/desktop/";
    mainProgram = "sfl";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
}
