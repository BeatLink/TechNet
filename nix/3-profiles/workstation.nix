# Workstation profile: interactive Cinnamon desktop environment, desktop networking/audio, and daily driver apps

{
    config,
    inputs,
    lib,
    ...
}:
{
    options.technet.profiles.workstation.enable =
        lib.mkEnableOption "the interactive desktop workstation profile";

    config = lib.mkIf config.technet.profiles.workstation.enable {
        programs.fuse.userAllowOther = lib.mkDefault true;

        home-manager.sharedModules = [
            inputs.xdg-autostart.homeManagerModules.xdg-autostart
        ];

        technet = {
            profiles.desktop.enable = lib.mkDefault true;

            security.sops.secretServiceKey.enable = lib.mkDefault true;
            system.memoryGuard.enable = lib.mkDefault true;

            desktop = {
                appSlices.enable = lib.mkDefault true;
                cinnamon.enable = lib.mkDefault true;
            };
            theme.enable = lib.mkDefault true;

            networking = {
                networkManager.enable = lib.mkDefault true;
                wireguard.networkManager.enable = lib.mkDefault true;
                bluetooth = {
                    enable = lib.mkDefault true;
                    pairing.enable = lib.mkDefault true;
                };
            };

            media = {
                audio = {
                    enable = lib.mkDefault true;
                    clientTools.enable = lib.mkDefault true;
                };
                codecs.enable = lib.mkDefault true;
            };

            services.nginx.localNames = lib.mkDefault true;

            apps = {
                firefox.enable = lib.mkDefault true;

                comms = {
                    discord.enable = lib.mkDefault true;
                    element.enable = lib.mkDefault true;
                    thunderbird.enable = lib.mkDefault true;
                    whatsapp.enable = lib.mkDefault true;
                };

                core = {
                    codex.enable = lib.mkDefault true;
                    keepassxc.enable = lib.mkDefault true;
                    trilium.enable = lib.mkDefault true;
                    xBooks.enable = lib.mkDefault true;
                    xBudget.enable = lib.mkDefault true;
                    xControl.enable = lib.mkDefault true;
                    xFitness.enable = lib.mkDefault true;
                    xGames.enable = lib.mkDefault true;
                    xMovies.enable = lib.mkDefault true;
                    xPad.enable = lib.mkDefault true;
                    xStream.enable = lib.mkDefault true;
                    xTasks.enable = lib.mkDefault true;
                };

                fun = {
                    calibreWeb.enable = lib.mkDefault true;
                    gmusicbrowser.enable = lib.mkDefault true;
                    lmms.enable = lib.mkDefault true;
                    newsflash.enable = lib.mkDefault true;
                    picard.enable = lib.mkDefault true;
                    playitslowly.enable = lib.mkDefault true;
                    quodlibet.enable = lib.mkDefault true;
                    stremio.enable = lib.mkDefault true;
                    vlc.enable = lib.mkDefault true;
                    xMusic.enable = lib.mkDefault true;
                };

                system = {
                    baobab.enable = lib.mkDefault true;
                    blueman.enable = lib.mkDefault true;
                    context.enable = lib.mkDefault true;
                    dconfEditor.enable = lib.mkDefault true;
                    missionCenter.enable = lib.mkDefault false; # Does not build in nixpkgs cdaea04; back on once the pin has NixOS/nixpkgs#607267
                    nemo = {
                        enable = lib.mkDefault true;
                        trilium.enable = lib.mkDefault true;
                    };
                    tilix.enable = lib.mkDefault true;
                    variety.enable = lib.mkDefault true;
                };

                technet = {
                    battletimeCompanion.enable = lib.mkDefault true;
                    rebindClevis.enable = lib.mkDefault true;
                    rotatePassphrase.enable = lib.mkDefault true;
                    syncthingDesktop.enable = lib.mkDefault true;
                };

                tools = {
                    adb.enable = lib.mkDefault true;
                    calculator.enable = lib.mkDefault true;
                    cheese.enable = lib.mkDefault true;
                    czkawka.enable = lib.mkDefault true;
                    drawio.enable = lib.mkDefault true;
                    fileroller.enable = lib.mkDefault true;
                    galleryDl.enable = lib.mkDefault true;
                    inkscape.enable = lib.mkDefault true;
                    libreoffice.enable = lib.mkDefault true;
                    linuxSidebar.enable = lib.mkDefault true;
                    packetTracer.enable = lib.mkDefault true;
                    pix.enable = lib.mkDefault true;
                    separator.enable = lib.mkDefault true;
                    universalAndroidDebloater.enable = lib.mkDefault true;
                    videoDownloader.enable = lib.mkDefault true;
                    virtManager.enable = lib.mkDefault true;
                    wmctrl.enable = lib.mkDefault true;
                    xed.enable = lib.mkDefault true;
                    xreader.enable = lib.mkDefault true;
                    xviewer.enable = lib.mkDefault true;
                };
            };
        };
    };
}
