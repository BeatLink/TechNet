# Valent #############################################################################################################################################
#
# KDE Connect implementation pairing the phone and the laptop, on the port range the protocol requires.
#
# Started by its own XDG autostart entry, so there is no unit here: one declared alongside it raced the autostarted copy for
# ca.andyholmes.Valent, lost, and was restarted 4819 times in a night, holding a third of a core and 10C the whole time.
#
# No dconf export belongs here: it would carry one host's peers and pairing state to every host, so those live beside each host's own module.
#
# Off on a host that shows another's copy instead, as Thor shows Heimdall's over waypipe: a second one there would answer the same protocol on the
# same network as a separate peer.
#

{ config, lib, ... }:
{
    options.technet.apps.valent.enable =
        lib.mkEnableOption "a Valent of this host's own, paired as a KDE Connect peer";

    config = lib.mkIf config.technet.apps.valent.enable {
        networking.firewall = rec {
            allowedTCPPortRanges = [
                {
                    from = 1714;
                    to = 1764;
                }
            ];
            allowedUDPPortRanges = allowedTCPPortRanges;
        };
        home-manager.users.beatlink =
            { pkgs, ... }:
            {
                # Set per host, because a dconf export is one file for every host and carries whichever machine it was exported from.
                dconf.settings."ca/andyholmes/valent".name = config.networking.hostName;

                home = {
                    packages = [ pkgs.valent ];
                    persistence."/Storage/Apps/TechNet/Valent" = {
                        directories = [
                            ".cache/valent"
                            ".config/valent"
                        ];
                    };
                };
            };
    };
}
