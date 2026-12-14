{
  description = "Cross-platform graphical front-end for Rockchip's rkdeveloptool";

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
      forAllSystems = nixpkgs.lib.genAttrs systems;

      version =
        let
          initPy = builtins.readFile ./rkdeveloptool-gui/__init__.py;
          m = builtins.match ''.*__version__ = "([^"]+)".*'' initPy;
        in
        if m != null then builtins.head m else "0-unstable";

      mkPackage =
        pkgs:
        let
          inherit (pkgs) lib python3Packages qt6;
        in
        python3Packages.buildPythonApplication {
          pname = "rkdeveloptool-gui";
          inherit version;
          pyproject = true;
          src = lib.cleanSource self;

          build-system = [
            python3Packages.setuptools
            python3Packages.wheel
          ];

          nativeBuildInputs = [
            pkgs.desktop-file-utils
            qt6.wrapQtAppsHook
          ];

          buildInputs = [
            qt6.qtbase
            qt6.qtwayland
          ];

          dependencies = [
            python3Packages.pyside6
            python3Packages.dbus-python
          ];

          dontWrapQtApps = true;

          preFixup = ''
            makeWrapperArgs+=(
              "''${qtWrapperArgs[@]}"
              --prefix PATH : "${lib.makeBinPath [ pkgs.rkdeveloptool ]}"
            )
          '';

          postInstall = ''
            install -Dm644 packaging/io.github.gahingwoo.rkdeveloptool_gui.desktop \
              "$out/share/applications/io.github.gahingwoo.rkdeveloptool_gui.desktop"
            substituteInPlace "$out/share/applications/io.github.gahingwoo.rkdeveloptool_gui.desktop" \
              --replace-fail 'Exec=rkdeveloptool-gui' "Exec=$out/bin/rkdeveloptool-gui"
            desktop-file-validate "$out/share/applications/io.github.gahingwoo.rkdeveloptool_gui.desktop"

            mkdir -p "$out/share/icons"
            cp -r packaging/icon/hicolor "$out/share/icons/"

            install -Dm644 packaging/io.github.gahingwoo.rkdeveloptool_gui.appdata.xml \
              "$out/share/metainfo/io.github.gahingwoo.rkdeveloptool_gui.appdata.xml"

            install -Dm644 packaging/70-rkdeveloptool-gui.rules \
              "$out/lib/udev/rules.d/70-rkdeveloptool-gui.rules"
          '';

          doCheck = false;
          pythonImportsCheck = [ "rkdeveloptool_gui" ];

          meta = {
            description = "Graphical firmware flashing and device management for Rockchip boards";
            homepage = "https://github.com/gahingwoo/RKDevelopTool-GUI";
            license = lib.licenses.gpl3Only;
            platforms = systems;
            mainProgram = "rkdeveloptool-gui";
          };
        };
    in
    {
      overlays.default = final: _prev: {
        rkdeveloptool-gui = mkPackage final;
      };

      packages = forAllSystems (
        system:
        let
          pkgs = import nixpkgs { inherit system; };
          pkg = mkPackage pkgs;
        in
        {
          default = pkg;
          rkdeveloptool-gui = pkg;
        }
      );

      apps = forAllSystems (system: {
        default = {
          type = "app";
          program = "${self.packages.${system}.rkdeveloptool-gui}/bin/rkdeveloptool-gui";
          meta = self.packages.${system}.rkdeveloptool-gui.meta;
        };
      });

      checks = forAllSystems (
        system:
        let
          pkgs = import nixpkgs { inherit system; };
          pkg = self.packages.${system}.rkdeveloptool-gui;
          pythonEnv = pkgs.python3.withPackages (ps: [
            ps.pyside6
            ps.dbus-python
            ps.certifi
          ]);
        in
        {
          rkdeveloptool-gui = pkg;

          smoke = pkgs.runCommand "rkdeveloptool-gui-smoke" { } ''
            export QT_QPA_PLATFORM=offscreen
            export QT_PLUGIN_PATH="${pkgs.qt6.qtbase}/${pkgs.qt6.qtbase.qtPluginPrefix}:${pkgs.qt6.qtsvg}/${pkgs.qt6.qtbase.qtPluginPrefix}"
            export FONTCONFIG_FILE="${pkgs.makeFontsConf { fontDirectories = [ pkgs.dejavu_fonts ]; }}"
            export PYTHONPATH="${pkg}/${pkgs.python3.sitePackages}"
            ${pythonEnv.interpreter} ${self}/tests/smoke.py
            touch "$out"
          '';

          formatting = pkgs.runCommand "check-nixfmt" { nativeBuildInputs = [ pkgs.nixfmt ]; } ''
            nixfmt --check ${self}/flake.nix
            touch "$out"
          '';
        }
      );

      nixosModules.default =
        { pkgs, ... }:
        let
          pkg = self.packages.${pkgs.stdenv.hostPlatform.system}.rkdeveloptool-gui;
        in
        {
          environment.systemPackages = [ pkg ];
          services.udev.packages = [ pkg ];
        };

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt-tree);
    };
}
