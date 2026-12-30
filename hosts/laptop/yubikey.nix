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
  security.pam.u2f.settings = {
    cue = true;
    # Key handles + public keys only (not secret), so a fresh install has
    # touch-sudo at once. New key: `pamu2fcfg -n` and append to this line.
    # Interpolated so the file is copied into the closure; a bare path is only
    # stringified into the PAM line and points at a store path that never exists.
    authfile = "${./u2f_keys}";
  };
  security.pam.services.sudo.u2f.enable = true;
}
