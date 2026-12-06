# Fail2Ban ###########################################################################################################################################
#
# Bans IPs that repeatedly fail SSH authentication, as defence in depth behind the key-only auth in nix/5-modules/services/ssh.nix.
#

{ config, lib, ... }:
{
    options.technet.security.fail2ban.enable =
        lib.mkEnableOption "banning IPs that repeatedly fail SSH authentication";

    config = lib.mkIf config.technet.security.fail2ban.enable {
        users.groups."fail2ban".gid = 971;
        services.fail2ban = {
            enable = true;
            maxretry = 5;
            bantime = "1h";
            bantime-increment = {
                enable = true; # Repeat offenders get longer bans each time
                maxtime = "1w";
            };
            ignoreIP = [
                "10.100.100.0/24" # TechNet internal network
                "192.168.0.0/24" # LAN
            ];
        };
    };
}
