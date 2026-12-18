{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.sing-box-gui;

  # The daemon runs proxy tools as the session owner with a clean environment.
  # Providing the schemas only in the systemd unit would not reach gsettings.
  gsettings = pkgs.writeShellScriptBin "gsettings" ''
    export GSETTINGS_SCHEMA_DIR=${pkgs.glib.getSchemaPath pkgs.gsettings-desktop-schemas}
    export GIO_EXTRA_MODULES=${pkgs.dconf.lib}/lib/gio/modules
    exec ${pkgs.glib.bin}/bin/gsettings "$@"
  '';
in
{
  options.programs.sing-box-gui = {
    enable = lib.mkEnableOption "the sing-box desktop client and its system daemon" // {
      description = ''
        Whether to enable sing-box for Linux (SFL) and its privileged desktop
        daemon. The first client to connect claims the service. Taking over
        from another user requires authentication through a Polkit agent.

        This is independent of {option}`services.sing-box`, which runs the
        command-line client with a declarative configuration.
      '';
    };

    package = lib.mkPackageOption pkgs "sing-box-gui" { };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    security.polkit = {
      enable = true;
      # SFL uses pkexec to start or repair the service from the GUI.
      enablePkexecWrapper = lib.mkDefault true;
    };

    systemd.packages = [ cfg.package ];
    systemd.services.sing-box-daemon = {
      overrideStrategy = "asDropin";
      wantedBy = [ "multi-user.target" ];
      path =
        if config.services.desktopManager.plasma6.enable then
          [
            pkgs.kdePackages.kconfig
            pkgs.dbus
          ]
        else
          lib.optional config.programs.dconf.enable gsettings;
    };
  };

  meta.maintainers = with lib.maintainers; [ dfjay ];
}
