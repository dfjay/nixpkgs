{ config, lib, ... }:
{
  name = "sing-box-gui";
  meta.maintainers = with lib.maintainers; [ dfjay ];

  nodes.machine = {
    imports = [
      ./common/user-account.nix
      ./common/x11.nix
    ];

    test-support.displayManager.auto.user = "alice";
    environment.variables.XAUTHORITY = "/home/alice/.Xauthority";
    programs.sing-box-gui.enable = true;
  };

  testScript = ''
    machine.wait_for_unit("sing-box-daemon.service")
    machine.wait_until_succeeds("test -S /run/sing-box.socket")
    machine.succeed("pkaction --action-id io.nekohasekai.sfl.take-over-service")

    machine.wait_for_x()
    uid = machine.succeed("id -u alice").strip()
    bus = f"DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/{uid}/bus"
    machine.execute(f"runuser -u alice -- env {bus} sfl >&2 &")
    machine.wait_for_window("sing-box")

    # The daemon records the owner only after the client claims the service.
    owner = "/var/lib/sing-box-daemon/owner.json"
    machine.wait_for_file(owner)
    owner_uid = machine.succeed(f"${lib.getExe config.node.pkgs.jq} -r .user_id {owner}")
    assert owner_uid.strip() == uid
  '';
}
