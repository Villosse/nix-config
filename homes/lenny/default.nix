{
  outputs,
  inputs,
  username,
  stateVersion,
  ...
}: {
  imports =
    [
      inputs.sops-nix.homeManagerModules.sops

      ./nixpkgs.nix
      ./packages.nix
      ./displays.nix
      ./ssh-config.nix

      ../common/scripts

      # Shell & CLI
      ../common/apps/bash
      ../common/apps/zsh
      ../common/apps/direnv
      ../common/apps/fzf
      ../common/apps/git
      ../common/apps/ssh
      ../common/apps/cava

      # Editors, AI & languages
      ../common/apps/emacs
      ../common/apps/claude
      ../common/apps/antigravity
      ../common/apps/ocaml
      ../common/apps/rocq

      # Desktop
      ../common/apps/rio
      ../common/windowManagers/sway
      ../common/launchers/bemenu
      ../common/notifications/swaync
      ../common/widgets/gtk
      ../common/widgets/quickshell
      ../common/widgets/wlogout
    ]
    ++ (builtins.attrValues outputs.homeManagerModules);

  home.username = username;
  home.homeDirectory = "/home/${username}";
  home.stateVersion = stateVersion;

  languages.ocaml.enable = true;
  languages.rocq.enable = true;

  mail = {
    enable = true;
    address = "lenny.chiadmi@gmail.com";
    realName = "Lenny Chiadmi-Delage";
  };

  manual.manpages.enable = false;
  fonts.fontconfig.enable = true;

  programs.git = {
    enable = true;
    settings.user = {
      name = "lenny.chiadmi-delage";
      email = "lenny.chiadmi-delage@epita.fr";
    };
  };

  services.ssh-agent.enable = true;
  programs.home-manager.enable = true;
}
