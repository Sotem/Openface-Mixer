{
  description = "Openface Mixer — a TotalMix-style mixer for RME audio interfaces on Linux";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f (import nixpkgs { inherit system; }));

      engineSrcs = [
        "engine/openface-mixer-engine.c"
        "engine/backend_digiface.c"
        "engine/digiface_usb.c"
        "engine/fireface_fw.c"
        "engine/fireface_usb.c"
        "engine/hdspe.c"
      ];
      engineHdrs = [
        "engine/backend.h"
        "engine/digiface_usb.h"
        "engine/fireface_fw.h"
        "engine/fireface_usb.h"
        "engine/hdspe.h"
        "engine/shm_layout.h"
      ];

      mkEngine =
        pkgs:
        pkgs.stdenv.mkDerivation {
          pname = "openface-mixer-engine";
          version = self.shortRev or "0.3.0";

          src = pkgs.lib.cleanSource self;

          nativeBuildInputs = [
            pkgs.pkg-config
          ];

          buildInputs = [
            pkgs.pipewire.dev
            pkgs.libusb1
            pkgs.alsa-lib
          ];

          buildPhase = ''
            runHook preBuild
            cc -O2 -Wall -Wextra -Wno-unused-parameter -pthread \
              -o openface-mixer-engine \
              ${pkgs.lib.concatStringsSep " " engineSrcs} \
              $(pkg-config --cflags --libs libpipewire-0.3 libusb-1.0) \
              -lm
            runHook postBuild
          '';

          installPhase = ''
            runHook preInstall
            install -Dm755 openface-mixer-engine "$out/bin/openface-mixer-engine"
            runHook postInstall
          '';

          meta = {
            description = "C engine that drives the RME interface's DSP mixer";
            license = pkgs.lib.licenses.gpl3Plus;
            platforms = pkgs.lib.platforms.linux;
            mainProgram = "openface-mixer-engine";
          };
        };

      mkApp =
        pkgs:
        let
          engine = mkEngine pkgs;
          pythonEnv = pkgs.python312.withPackages (ps: [
            ps.pyside6
          ]);
        in
        pkgs.stdenv.mkDerivation {
          pname = "openface-mixer";
          version = self.shortRev or "0.3.0";

          src = pkgs.lib.cleanSource self;

          nativeBuildInputs = [
            pkgs.makeWrapper
          ];

          dontBuild = true;

          installPhase = ''
            runHook preInstall

            # Python GUI package
            mkdir -p "$out/share/openface-mixer"
            cp -r openface_mixer "$out/share/openface-mixer/"
            find "$out/share/openface-mixer" -name __pycache__ -prune -exec rm -rf {} +

            # Engine binary
            install -Dm755 ${engine}/bin/openface-mixer-engine "$out/bin/openface-mixer-engine"

            # Launcher
            makeWrapper ${pythonEnv}/bin/python "$out/bin/openface-mixer" \
              --set PYTHONPATH "$out/share/openface-mixer" \
              --add-flags "-m openface_mixer"

            # Desktop entry and icon
            install -Dm644 packaging/openface-mixer.desktop \
              "$out/share/applications/openface-mixer.desktop"
            install -Dm644 openface_mixer/openface-mixer.svg \
              "$out/share/icons/hicolor/scalable/apps/openface-mixer.svg"

            # Udev rules
            install -Dm644 packaging/70-rme-digiface.rules \
              "$out/lib/udev/rules.d/70-rme-digiface.rules"
            install -Dm644 packaging/70-rme-fireface.rules \
              "$out/lib/udev/rules.d/70-rme-fireface.rules"

            runHook postInstall
          '';

          runtimeInputs = [
            pkgs.pipewire
            pkgs.alsa-utils
            pkgs.libpulseaudio
          ];

          meta = {
            description = "TotalMix-style mixer for RME Digiface USB, Fireface 802/800/400/UCX II and HDSPe cards";
            homepage = "https://github.com/Laurent-Bouchard/Openface-Mixer";
            license = pkgs.lib.licenses.gpl3Plus;
            platforms = pkgs.lib.platforms.linux;
            mainProgram = "openface-mixer";
          };
        };
    in
    {
      packages = forAllSystems (pkgs: {
        default = mkApp pkgs;
        openface-mixer = mkApp pkgs;
        engine = mkEngine pkgs;
      });

      apps = forAllSystems (pkgs: {
        default = {
          type = "app";
          program = "${mkApp pkgs}/bin/openface-mixer";
          meta = {
            description = "TotalMix-style mixer for RME audio interfaces";
            mainProgram = "openface-mixer";
          };
        };
      });

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = [
            pkgs.gcc
            pkgs.pkg-config
            pkgs.pipewire.dev
            pkgs.libusb1
            pkgs.alsa-lib
            (pkgs.python312.withPackages (ps: [ ps.pyside6 ]))
            pkgs.alsa-utils
            pkgs.libpulseaudio
          ];

          shellHook = ''
            echo "Openface Mixer dev shell"
            echo "  make engine   — build the C engine"
            echo "  make test     — run unit tests"
            echo "  make run      — run the GUI from source"
          '';
        };
      });

      formatter = forAllSystems (pkgs: pkgs.nixfmt);
    };
}
