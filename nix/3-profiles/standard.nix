# Standard profile: the baseline every full TechNet host starts from; builds on minimal with impermanence, storage, sops, and fleet defaults

{ config, lib, ... }:
{
    options.technet.profiles.standard.enable = lib.mkEnableOption "the standard baseline profile";

    config = lib.mkIf config.technet.profiles.standard.enable {
        technet = {
            profiles.minimal.enable = lib.mkDefault true;

            system = {
                accountIds.enable = lib.mkDefault true;
                tmpfilesResetup.enable = lib.mkDefault true;
                packages.unfree.enable = lib.mkDefault true;
                nix = {
                    resourceProtection.enable = lib.mkDefault true;
                    nixIndex.enable = lib.mkDefault true;
                    githubToken.enable = lib.mkDefault true;
                    xAppsCache.enable = lib.mkDefault true;
                };
            };

            boot.recovery.enable = lib.mkDefault true;
            core.resourceProtection.enable = lib.mkDefault true;

            hardware = {
                fwupd.enable = lib.mkDefault true;
                smartd.enable = lib.mkDefault true;
                redistributableFirmware.enable = lib.mkDefault true;
            };

            security = {
                fail2ban.enable = lib.mkDefault true;
                certs.enable = lib.mkDefault true;
            };

            filesystems = {
                storage.enable = lib.mkDefault true;
                impermanence.enable = lib.mkDefault true;
                temporaryFiles.enable = lib.mkDefault true;
                swap.type = lib.mkDefault "zram";
            };

            apps = {
                system.sops.enable = lib.mkDefault true;
                programming = {
                    claude.enable = lib.mkDefault true;
                    git.enable = lib.mkDefault true;
                };
                shell = {
                    bash.enable = lib.mkDefault true;
                    prompt.enable = lib.mkDefault true;
                    aliases.enable = lib.mkDefault true;
                    atuin.client.enable = lib.mkDefault true;
                };
            };

            services.borg.enable = lib.mkDefault true;
        };
    };
}
