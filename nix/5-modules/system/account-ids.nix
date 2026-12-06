# Account IDs ########################################################################################################################################
#
# Every account has one uid and gid across the fleet, so files keep their owner when they move between hosts and a fresh root drive never
# renumbers them. Each number is set where the account is made: people in nix/2-users, services in their modules, and below, the accounts NixOS
# creates on its own, each pinned only while the option that creates it is on. The check fails the build when an account is left unnumbered.
#

{ config, lib, ... }:
let
    users = {
        nscd = {
            when = config.services.nscd.enable;
            uid = 991;
            gid = 990;
        };
        rtkit = {
            when = config.security.rtkit.enable;
            uid = 986;
            gid = 984;
        };
        systemd-oom = {
            when = config.systemd.oomd.enable;
            uid = 984;
            gid = 981;
        };
        wpa_supplicant = {
            when = config.networking.wireless.enable;
            uid = 972;
            gid = 963;
        };
        colord = {
            when = config.services.colord.enable;
            uid = 950;
            gid = 950;
        };
        nm-iodine = {
            when = config.networking.networkmanager.enable;
            uid = 949;
        };
        geoclue = {
            when = config.services.geoclue2.enable;
            uid = 947;
            gid = 947;
        };
        gnome-remote-desktop = {
            when = config.services.gnome.gnome-remote-desktop.enable;
            uid = 946;
            gid = 946;
        };
    };

    groups = {
        polkituser = {
            when = config.security.polkit.enable;
            gid = 987;
        };
        systemd-coredump = {
            when = config.systemd.coredump.enable;
            gid = 982;
        };
        gamemode = {
            when = config.programs.gamemode.enable;
            gid = 945;
        };
        i2c = {
            when = config.hardware.i2c.enable;
            gid = 944;
        };
        resolvconf = {
            when = config.networking.resolvconf.enable;
            gid = 943;
        };
        feedbackd = {
            when = config.programs.feedbackd.enable;
            gid = 942;
        };
        gnome-initial-setup = {
            when = config.services.gnome.gnome-initial-setup.enable;
            gid = 941;
        };
        uinput = {
            when = config.hardware.uinput.enable;
            gid = 940;
        };
    };

    unnumberedUsers = lib.attrNames (lib.filterAttrs (_: user: user.uid == null) config.users.users);
    unnumberedGroups = lib.attrNames (
        lib.filterAttrs (_: group: group.gid == null) config.users.groups
    );
in
{
    options.technet.system.accountIds.enable =
        lib.mkEnableOption "fixed ids for the accounts NixOS creates, and the check that every account has one";

    config = lib.mkIf config.technet.system.accountIds.enable {
        users.users = lib.mapAttrs (_: account: lib.mkIf account.when { inherit (account) uid; }) users;
        users.groups = lib.mkMerge [
            (lib.mapAttrs (_: account: lib.mkIf account.when { inherit (account) gid; }) groups)
            (lib.mapAttrs (_: account: lib.mkIf account.when { inherit (account) gid; }) (
                lib.filterAttrs (_: account: account ? gid) users
            ))
        ];

        assertions = [
            {
                assertion = unnumberedUsers == [ ];
                message = "Users with no fixed uid: ${lib.concatStringsSep ", " unnumberedUsers}; set one where the account is defined.";
            }
            {
                assertion = unnumberedGroups == [ ];
                message = "Groups with no fixed gid: ${lib.concatStringsSep ", " unnumberedGroups}; set one where the group is defined.";
            }
        ];
    };
}
