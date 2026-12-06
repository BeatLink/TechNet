# Standard profile: the baseline every TechNet host starts from; each flag is a default a host can override

{ config, lib, ... }:
{
    options.technet.profiles.standard.enable = lib.mkEnableOption "the standard baseline profile";

    config = lib.mkIf config.technet.profiles.standard.enable {
        technet.system.locale.enable = lib.mkDefault true;
        technet.system.dbus.enable = lib.mkDefault true;
        technet.system.accountIds.enable = lib.mkDefault true;
        technet.services.ssh.enable = lib.mkDefault true;
        technet.users.common.enable = lib.mkDefault true;
        technet.users.root.enable = lib.mkDefault true;
        technet.users.beatlink.enable = lib.mkDefault true;
        technet.system.nix.flakes.enable = lib.mkDefault true;
        technet.system.nix.garbageCollection.enable = lib.mkDefault true;
        technet.system.nix.resourceProtection.enable = lib.mkDefault true;
        technet.system.nix.attic.substitute.enable = lib.mkDefault true;
        technet.system.nix.nixIndex.enable = lib.mkDefault true;
        technet.system.nix.githubToken.enable = lib.mkDefault true;
        technet.core.fileLimits.enable = lib.mkDefault true;
        technet.core.magicSysrq.enable = lib.mkDefault true;
        technet.core.rebootOnPanic.enable = lib.mkDefault true;
        technet.boot.recovery.enable = lib.mkDefault true;
        technet.core.resourceProtection.enable = lib.mkDefault true;
        technet.hardware.fwupd.enable = lib.mkDefault true;
        technet.hardware.smartd.enable = lib.mkDefault true;
        technet.apps.system.sops.enable = lib.mkDefault true;
        technet.apps.programming.claude.enable = lib.mkDefault true;
        technet.apps.programming.git.enable = lib.mkDefault true;
        technet.services.xMonitor.access.enable = lib.mkDefault true;
        technet.security.fail2ban.enable = lib.mkDefault true;
        technet.security.certs.enable = lib.mkDefault true;
        technet.security.firewall.enable = lib.mkDefault true;
        technet.services.borg.enable = lib.mkDefault true;
        technet.filesystems.storage.enable = lib.mkDefault true;
        technet.filesystems.impermanence.enable = lib.mkDefault true;
        technet.filesystems.temporaryFiles.enable = lib.mkDefault true;
        technet.filesystems.swap.type = lib.mkDefault "zram";
        technet.system.tmpfilesResetup.enable = lib.mkDefault true;
        technet.system.packages.unfree.enable = lib.mkDefault true;
        technet.system.packages.minimal.enable = lib.mkDefault true;
        technet.hardware.redistributableFirmware.enable = lib.mkDefault true;
        technet.apps.shell.bash.enable = lib.mkDefault true;
        technet.apps.shell.prompt.enable = lib.mkDefault true;
        technet.apps.shell.aliases.enable = lib.mkDefault true;
        technet.apps.shell.atuin.client.enable = lib.mkDefault true;
        technet.apps.cliTools.enable = lib.mkDefault true;
    };
}
