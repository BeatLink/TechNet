{
    description = "flake for TechNet";

    inputs = {
        nixpkgs = {
            url = "github:NixOS/nixpkgs/nixos-unstable";
        };
        # The unstable revision whose atuin aarch64 hosts keep, since cache.nixos.org has a build of it and a newer one migrated their history past stable's
        nixpkgs-atuin = {
            url = "github:NixOS/nixpkgs/02c087f3fe673c9e317f206a627cb6b910336dbe";
        };
        nix-index-database = {
            url = "github:nix-community/nix-index-database";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        mobile-nixos = {
            url = "github:NixOS/mobile-nixos";
            flake = false;
        };
        sops-nix = {
            url = "github:Mic92/sops-nix";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        disko = {
            url = "github:nix-community/disko";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        impermanence = {
            url = "github:nix-community/impermanence";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        arion = {
            url = "github:hercules-ci/arion";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        blockurl = {
            url = "github:BeatLink/BlockURL?dir=sync-server";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        home-manager = {
            url = "github:nix-community/home-manager";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        xdg-autostart = {
            url = "github:Zocker1999NET/home-manager-xdg-autostart";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        gmusicbrowser = {
            url = "github:BeatLink/gmusicbrowser-nix-flake";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        halon = {
            url = "github:x-tech-laboratories/X-Themes";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        claude-chat-manager = {
            url = "github:BeatLink/claude-chat-manager";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        tray-drawer = {
            url = "github:BeatLink/TrayDrawer";
            flake = false;
        };
        x-music = {
            url = "github:x-tech-laboratories/X-Music?dir=nix";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        x-tasks = {
            url = "github:x-tech-laboratories/X-Tasks?dir=nix";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        x-fitness = {
            url = "github:x-tech-laboratories/X-Fitness?dir=nix";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        x-media-tracker = {
            url = "github:x-tech-laboratories/X-Media-Tracker?dir=nix";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        x-budget = {
            url = "github:x-tech-laboratories/X-Budget?dir=nix";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        x-stream = {
            url = "github:x-tech-laboratories/X-Stream?dir=nix";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        codex = {
            url = "github:x-tech-laboratories/CODEX?dir=nix";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        playitslowly = {
            url = "github:BeatLink/playitslowly";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        battletime = {
            url = "github:BeatLink/BattleTime";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        # git+ and submodules=1, not github:, because the stock themes are a submodule and a tarball fetch drops them
        web-greeter = {
            url = "git+https://github.com/BeatLink/web-greeter?ref=nix-flake&submodules=1";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        linux-sidebar = {
            url = "github:BeatLink/linux-sidebar";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        nemo-trilium = {
            url = "github:Trilium-Community/nemo-trilium";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        nixos-plymouth = {
            url = "github:x-tech-laboratories/X-Plymouth/33b308bfc0e9411e5c96bc114b9f7e83e7c7fd2c"; # The phone theme copies this revision's throbber frames, which later X-Plymouth dropped
        };
        x-plymouth = {
            url = "github:x-tech-laboratories/X-Plymouth";
        };
        app-separators = {
            url = "github:/BeatLink/Plank-Separator";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        # Deliberately does NOT follow nixpkgs: its CI builds this package against its own pin and pushes the result to claude-code.cachix.org, and
        # overriding nixpkgs changes the derivation and turns a substitution back into a local build of a 216MB closure on every bump.
        claude-code = {
            url = "github:sadjow/claude-code-nix";
        };
        calibre-web-nextgen = {
            url = "github:BeatLink/Calibre-Web-NextGen/feat/nix-services";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        lnxlink = {
            url = "github:BeatLink/lnxlink";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        nix-vscode-extensions = {
            url = "github:nix-community/nix-vscode-extensions";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        x-monitor = {
            url = "github:x-tech-laboratories/X-Monitor?dir=nix";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        x-backups = {
            url = "github:x-tech-laboratories/X-Backups?dir=nix";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        x-nix = {
            # X-Nix's flake lives in nix/ since it runs on X-App's base app.
            url = "github:x-tech-laboratories/X-Nix?dir=nix";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        context = {
            url = "github:BeatLink/Context";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        nixtool = {
            url = "github:BeatLink/NixTool";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        atuin-web = {
            url = "github:josegonzalez/atuin-web";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        nixos-hardware = {
            url = "github:NixOS/nixos-hardware";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        # megi's PinePhone kernel. Deliberately does NOT follow nixpkgs: the
        # binary cache it publishes is built against its own pin, and overriding
        # nixpkgs changes the stdenv, changes the derivation, and turns a one
        # minute substitution back into a multi-hour aarch64 build.
        pinephone-kernel = {
            url = "github:BeatLink/PinePhoneKernel";
        };
        pinephone-charge = {
            url = "github:BeatLink/PinePhoneCharge";
            inputs.nixpkgs.follows = "nixpkgs";
        };

        waypipe-desktop = {
            url = "github:BeatLink/WaypipeDesktop";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        # Points at the fork's branch until the Nix packaging lands in g0ldyy/comet
        comet = {
            url = "github:BeatLink/comet/nix-packaging";
            inputs.nixpkgs.follows = "nixpkgs";
        };
        battery-guardian = {
            url = "github:BeatLink/BatteryGuardian";
            inputs.nixpkgs.follows = "nixpkgs";
        };
    };
    outputs =
        inputs@{
            self,
            nixpkgs,
            nix-index-database,
            disko,
            impermanence,
            sops-nix,
            arion,
            home-manager,
            xdg-autostart,
            gmusicbrowser,
            halon,
            blockurl,
            mobile-nixos,
            app-separators,
            claude-code,
            calibre-web-nextgen,
            lnxlink,
            linux-sidebar,
            nemo-trilium,
            nixos-hardware,
            ...
        }:
        let
            technet = import ./nix/lib { inherit inputs; };
        in
        {
            # A host under nix/hosts replaces the hand-written entry of the same name, so drop that entry when moving one
            nixosConfigurations = {
                Ragnarok = nixpkgs.lib.nixosSystem {
                    specialArgs = { inherit inputs; };
                    modules = [
                        { nixpkgs.hostPlatform = "x86_64-linux"; }
                        { home-manager.extraSpecialArgs = { inherit inputs; }; }
                        nix-index-database.nixosModules.nix-index
                        disko.nixosModules.disko
                        impermanence.nixosModules.impermanence
                        sops-nix.nixosModules.sops
                        home-manager.nixosModules.home-manager
                        ./nix/modules
                        ./nix/0-common
                        ./nix/1-backup-server
                    ];
                };
                Rock64 = nixpkgs.lib.nixosSystem {
                    specialArgs = { inherit inputs; };
                    modules = [
                        { nixpkgs.hostPlatform = "aarch64-linux"; }
                        { home-manager.extraSpecialArgs = { inherit inputs; }; }
                        nix-index-database.nixosModules.nix-index
                        disko.nixosModules.disko
                        impermanence.nixosModules.impermanence
                        sops-nix.nixosModules.sops
                        home-manager.nixosModules.home-manager
                        ./nix/modules
                        ./nix/0-common
                        ./nix/6-rock64
                    ];
                };
                Heimdall = nixpkgs.lib.nixosSystem {
                    specialArgs = { inherit inputs; };
                    modules = [
                        { nixpkgs.hostPlatform = "x86_64-linux"; }
                        { home-manager.extraSpecialArgs = { inherit inputs; }; }
                        nix-index-database.nixosModules.nix-index
                        disko.nixosModules.disko
                        impermanence.nixosModules.impermanence
                        sops-nix.nixosModules.sops
                        home-manager.nixosModules.home-manager
                        arion.nixosModules.arion
                        blockurl.nixosModules.blockurl
                        gmusicbrowser.nixosModules.default
                        calibre-web-nextgen.nixosModules.default
                        lnxlink.nixosModules.default
                        ./nix/modules
                        ./nix/0-common
                        ./nix/2-server
                    ];
                };
                Odin = nixpkgs.lib.nixosSystem {
                    specialArgs = { inherit inputs; };
                    modules = [
                        { nixpkgs.hostPlatform = "x86_64-linux"; }
                        {
                            home-manager = {
                                extraSpecialArgs = { inherit inputs; };
                                sharedModules = [
                                    xdg-autostart.homeManagerModules.xdg-autostart
                                    gmusicbrowser.homeManagerModules.gmusicbrowser
                                    lnxlink.homeModules.default
                                    linux-sidebar.homeManagerModules.default
                                    halon.homeManagerModules.halon
                                    nemo-trilium.homeManagerModules.default
                                ];
                            };
                        }
                        nix-index-database.nixosModules.nix-index
                        disko.nixosModules.disko
                        impermanence.nixosModules.impermanence
                        sops-nix.nixosModules.sops
                        home-manager.nixosModules.home-manager
                        halon.nixosModules.halon
                        nixos-hardware.nixosModules.lenovo-ideapad-15ach6
                        ./nix/modules
                        ./nix/0-common
                        ./nix/3-laptop
                    ];
                };
                Thor = nixpkgs.lib.nixosSystem {
                    specialArgs = { inherit inputs; };
                    modules = [
                        { nixpkgs.hostPlatform = "aarch64-linux"; }
                        { home-manager.extraSpecialArgs = { inherit inputs; }; }
                        nix-index-database.nixosModules.nix-index
                        disko.nixosModules.disko
                        impermanence.nixosModules.impermanence
                        sops-nix.nixosModules.sops
                        home-manager.nixosModules.home-manager
                        ./nix/modules
                        ./nix/0-common
                        ./nix/5-phone
                    ];
                };
            }
            // technet.mkHosts ./nix/hosts;

            # What CI evaluates: every host's system, grouped by the platform it runs on, so a host joins CI as soon as it is added
            checks =
                let
                    inherit (nixpkgs) lib;
                    # The Rock64 is a spare board that is not deployed (docs/rock64.md); its config stays, but CI no longer spends a runner on it
                    notInCi = [ "Rock64" ];
                    ciModules = {
                        Odin = [
                            {
                                nixpkgs.overlays = lib.mkAfter [
                                    (_final: prev: {
                                        # Packet Tracer's installer is added to the store by hand (docs/odin.md), so a runner cannot build it
                                        cisco-packet-tracer_9 = prev.emptyDirectory;
                                    })
                                ];
                            }
                        ];
                    };
                    ciSystem =
                        name: host:
                        (host.extendModules { modules = ciModules.${name} or [ ]; }).config.system.build.toplevel;
                in
                lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (
                    system:
                    lib.mapAttrs ciSystem (
                        lib.filterAttrs (
                            name: host: host.pkgs.stdenv.hostPlatform.system == system && !(lib.elem name notInCi)
                        ) self.nixosConfigurations
                    )
                );
        };
}
