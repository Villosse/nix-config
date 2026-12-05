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
  # Windows (own ESP on nvme1n1p1) is no longer in this menu: lanzaboote ignores
  # systemd-boot.windows, whose EFI shell wouldn't be signed anyway. Boot it from the firmware menu.
  boot.loader.efi.canTouchEfiVariables = true;

  # Unlock cryptroot with the TPM, no PIN; the passphrase stays as fallback.
  # Needs a one-time `systemd-cryptenroll --tpm2-device=auto --tpm2-pcrlock=...`.
  boot.initrd.luks.devices.cryptroot.crypttabExtraOpts = ["tpm2-device=auto"];

  environment.systemPackages = [pkgs.sbctl];
}
