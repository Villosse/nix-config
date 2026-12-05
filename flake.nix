{
  description = "NixOS + home-manager config for lenny's laptop";
  inputs = {
    nixpkgs-stable = {
      url = "github:nixos/nixpkgs/nixos-26.11";
    };

    nixpkgs = {
      url = "github:nixos/nixpkgs/nixpkgs-unstable";
    };

    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    ovm = {
      url = "gitlab:tiger/ovm/main?host=gitlab.lre.epita.fr";
    };
  };

  outputs = {
    self,
    nixpkgs,
    home-manager,
    ...
  } @ inputs: let
    forAllSystems = nixpkgs.lib.genAttrs [
      "x86_64-linux"
    ];
    # Shared by hosts/ and homes/.
    username = "lenny";
    stateVersion = "25.05";
  in {
    packages = forAllSystems (
      system:
        {
          ovm = inputs.ovm.packages.${system}.default;
          home-manager = home-manager.packages.${system}.default;
        }
        // (import ./pkgs nixpkgs.legacyPackages.${system})
    );

    overlays = import ./overlays {inherit (self) inputs outputs;};

    nixosModules = import ./modules/nixos;

    homeManagerModules = import ./modules/home-manager;

    nixosConfigurations = import ./hosts {
      inherit (self) inputs outputs;
      inherit username stateVersion;
    };

    homeConfigurations = import ./homes {
      inherit (self) inputs outputs;
      inherit username stateVersion;
    };

    formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.alejandra);
  };
}
