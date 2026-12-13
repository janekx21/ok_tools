{
  description = "Development shell for ok_tools";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      devShells = forAllSystems (
        pkgs:
        let
          # Local PostgreSQL in ./.postgres; credentials match test.cfg
          db-start = pkgs.writeShellScriptBin "db-start" ''
            set -e
            export PGDATA="$PWD/.postgres"
            export PGPASSWORD=okpass

            if [ ! -f "$PGDATA/PG_VERSION" ]; then
              initdb -U okuser --auth=scram-sha-256 --pwfile=<(echo okpass)
            fi

            # TCP on localhost only, no Unix socket
            pg_ctl status >/dev/null || \
              pg_ctl -w -l "$PGDATA/server.log" -o "-h localhost -p 5432 -k '''" start

            if ! psql -h localhost -U okuser -d postgres -tAc \
                "SELECT 1 FROM pg_database WHERE datname = 'oktools'" | grep -q 1; then
              createdb -h localhost -U okuser oktools
            fi
          '';

          db-stop = pkgs.writeShellScriptBin "db-stop" ''
            pg_ctl -D "$PWD/.postgres" stop
          '';
        in
        {
          default = pkgs.mkShell {
            packages = [
              pkgs.python311
              pkgs.pdftk
              pkgs.postgresql
              db-start
              db-stop
            ];

            shellHook = ''
              # Libraries that prebuilt Python wheels may load at runtime
              export LD_LIBRARY_PATH="${
                pkgs.lib.makeLibraryPath [
                  pkgs.stdenv.cc.cc.lib
                  pkgs.zlib
                ]
              }''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

              if [ ! -d .venv ]; then
                python3.11 -m venv .venv
              fi
              source .venv/bin/activate

              export OKTOOLS_CONFIG_FILE="''${OKTOOLS_CONFIG_FILE:-test.cfg}"
            '';
          };
        }
      );
    };
}
