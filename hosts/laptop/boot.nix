{
  pkgs,
  lib,
  ...
}: {
  boot = {
    kernelPackages = pkgs.linuxPackages_latest;
    kernelParams = [
      "acpi_osi=Linux"
      # Prevent spurious wakeups from USB and network while suspended
      "usbcore.autosuspend=1"
    ];
    loader = {
      # null waited at the menu forever (~29s of "loader" in systemd-analyze).
      timeout = 3;
      efi.canTouchEfiVariables = true;
      #      efi.efiSysMountPoint = "/boot";
    };
    kernel.sysctl = {
      "vm.max_map_count" = 2147483642;
    };
    tmp.cleanOnBoot = true;
  };

  systemd.services.bluetooth-unblock = {
    description = "Unblock bluetooth via rfkill";
    wantedBy = ["bluetooth.service"];
    before = ["bluetooth.service"];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "/run/current-system/sw/bin/rfkill unblock bluetooth";
    };
  };

  zramSwap = {
    enable = lib.mkForce false;
    algorithm = "zstd";
    memoryPercent = 50;
  };

  # Lid close → suspend; don't wake on lid-open from a bag
  services.logind.settings.Login = {
    HandleLidSwitch = "suspend";
    HandleLidSwitchExternalPower = "suspend";
    HandleSuspendKey = "suspend";
    IdleAction = "ignore";
  };
}
