{
  inputs,
  outputs,
  username,
  stateVersion,
}: {
  ${username} = inputs.home-manager.lib.homeManagerConfiguration {
    pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
    extraSpecialArgs = {
      rootPath = ../.;
      inherit inputs outputs username stateVersion;
    };
    modules = [./lenny];
  };
}
