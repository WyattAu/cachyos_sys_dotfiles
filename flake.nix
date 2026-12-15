{
  # Repo root flake — hosts repo-wide static checks (the NixOS VM tests
  # live in tests/, which is its own flake: `nix flake check` there).
  # Run: `nix build .#checks.x86_64-linux.opencode-config -L`
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
    in {
      checks.${system}.opencode-config = import tests/config.nix { inherit pkgs self; };

      # OpenSSL 3 devshell (2026-12-15): the host ships OpenSSL 4, which many
      # openssl-sys builds reject. Enter it before building repos that must
      # link openssl:  nix develop ~/.local/share/chezmoi#openssl3
      devShells.${system}.openssl3 = let
        # explicit 3.x: the default `openssl` attr may become 4.x
        ossl = pkgs.openssl_3_5 or pkgs.openssl;
      in pkgs.mkShell {
        packages = [ ossl pkgs.pkg-config ];
        OPENSSL_INCLUDE_DIR = "${ossl.dev}/include";
        OPENSSL_LIB_DIR = "${ossl.out}/lib";
        PKG_CONFIG_PATH = "${ossl.dev}/lib/pkgconfig";
        shellHook = ''
          echo "OpenSSL devshell: $(openssl version) (host may differ)"
        '';
      };
    };
}
