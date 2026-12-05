{
  inputs,
  outputs,
  username,
  stateVersion,
}: {
  laptop = inputs.nixpkgs.lib.nixosSystem {
    specialArgs = {inherit inputs outputs username stateVersion;};
    modules = [
      ./laptop
      ./common/configuration.nix
    ];
  };
}
