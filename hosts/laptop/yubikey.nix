{pkgs, ...}: {
  services.pcscd.enable = true;
  services.udev.packages = [pkgs.yubikey-personalization];

  environment.systemPackages = with pkgs; [
    yubioath-flutter # Yubico Authenticator
    yubikey-manager # ykman
    pam_u2f # pamu2fcfg, to register keys in ~/.config/Yubico/u2f_keys
  ];

  # Touching the key replaces the password, which still works without it
  # (control = "sufficient"): never set unixAuth = false.
  security.pam.u2f.settings.cue = true;
  security.pam.services.sudo.u2f.enable = true;
}
