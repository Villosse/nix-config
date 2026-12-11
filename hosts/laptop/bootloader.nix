{
  inputs,
  lib,
  pkgs,
  ...
}: {
  imports = [inputs.lanzaboote.nixosModules.lanzaboote];

  # Secure Boot: lanzaboote replaces the systemd-boot installer and signs the UKIs
  # with the keys in /var/lib/sbctl (created once with `sbctl create-keys`).
  boot.loader.systemd-boot.enable = lib.mkForce false;
  boot.lanzaboote = {
    enable = true;
    pkiBundle = "/var/lib/sbctl";
    # Keep the menu short; 2 keeps one rollback entry
    configurationLimit = 2;
    # Each switch predicts the next boot's PCRs into a pcrlock policy, so the TPM
    # unlock below survives kernel/initrd updates (PCR 0 firmware, 4 boot chain, 7 Secure Boot).
    measuredBoot = {
      enable = true;
      pcrs = [0 4 7];
    };
  };
  # Windows has its own ESP on the other disk, and lanzaboote ignores systemd-boot.windows
  # (its EFI shell isn't signed). Instead, copy the Microsoft-signed bootloader onto our ESP
  # at each switch: systemd-boot auto-detects it (`auto-windows`).
  # By UUID because the nvme0n1/nvme1n1 names swap between boots. Skipped at boot, where
  # activation runs before /boot is mounted. Subshell: a trap here would leak into activate.
  system.activationScripts.windowsBootEntry = ''
    if ${pkgs.util-linux}/bin/mountpoint -q /boot && [ -e /dev/disk/by-uuid/C2EB-CEE0 ]; then (
      tmp=$(mktemp -d)
      trap '${pkgs.util-linux}/bin/umount "$tmp"; rmdir "$tmp"' EXIT
      ${pkgs.util-linux}/bin/mount -o ro /dev/disk/by-uuid/C2EB-CEE0 "$tmp" # Windows ESP
      ${pkgs.rsync}/bin/rsync -r --delete "$tmp/EFI/Microsoft/" /boot/EFI/Microsoft/
    ) fi
  '';
  boot.loader.efi.canTouchEfiVariables = true;

  # Unlock cryptroot with the TPM, no PIN; the passphrase stays as fallback.
  # Needs a one-time `systemd-cryptenroll --tpm2-device=auto --tpm2-pcrlock=...`.
  boot.initrd.luks.devices.cryptroot.crypttabExtraOpts = ["tpm2-device=auto"];

  environment.systemPackages = [pkgs.sbctl];
}
