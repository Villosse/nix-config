{inputs, ...}: {
  additions = final: _prev: import ../pkgs final.pkgs;

  modifications = final: prev: {
    # Discord's updater can't start on Linux, so it only loads modules from build_info's
    # localModulesRoot, which nixpkgs doesn't set: splash loops on "Cannot find module
    # 'discord_desktop_core'". Drop once nixpkgs sets it.
    discord = prev.discord.override {
      unwrappedDiscord = prev.discord.unwrappedDiscord.overrideAttrs (old: {
        postInstall =
          (old.postInstall or "")
          + ''
            substituteInPlace $out/opt/Discord/resources/build_info.json --replace-fail \
              '"releaseChannel"' "\"localModulesRoot\": \"$out/opt/Discord/modules\", \"disableUpdater\": true, \"releaseChannel\""
          '';
      });
    };
  };

  stable-packages = final: _prev: {
    stable = import inputs.nixpkgs-stable {
      system = final.system;
    };
  };
}
