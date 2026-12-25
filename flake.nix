{
  description = "DevShell for BTL";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    {
      self,
      nixpkgs,
    }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
    in
    {
      devShells.${system}.default = pkgs.mkShell {
        buildInputs = with pkgs; [
          bison
          flex
          gdb
          gnumake
          libcxx
        ];
        shellHook = ''
          echo "Entering the development environment!"
        '';
      };
    };
}
