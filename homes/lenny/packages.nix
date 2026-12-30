{
  pkgs,
  inputs,
  ...
}: {
  home.packages = with pkgs; [
    neovim # TTY editor (EDITOR=nvim), replaces the nixvim flake
    inputs.ovm.packages.x86_64-linux.default
    nodejs_24
    yarn
    #    zulip

    docker-compose
    kubectl
    wireguard-tools
    discord
    showmethekey
    appimage-run
    glab
    sops
    age-plugin-yubikey # YubiKey as a sops recipient (.sops.yaml)
  ];
}
