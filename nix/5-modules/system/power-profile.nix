# Default Power Profile ##############################################################################################################################
#
# Selects a power-profiles-daemon profile at boot once the graphical target is reached.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    profile = config.technet.system.defaultPowerProfile;
in
{
    options.technet.system.defaultPowerProfile = lib.mkOption {
        type = lib.types.nullOr (
            lib.types.enum [
                "power-saver"
                "balanced"
                "performance"
            ]
        );
        default = null;
        description = "Optional power-profiles-daemon profile selected at boot.";
    };

    config = lib.mkIf (profile != null) {
        # power-profiles-daemon owns both EPP and scaling_max_freq and rewrites them on every profile change, so a static sysfs write does not survive;
        # the profile is the only durable knob. Upstream orders the daemon after multi-user.target, and a target is implicitly ordered after everything
        # it wants, so asking for this from multi-user.target is a cycle systemd breaks by dropping this job -- hooking it to graphical.target lets it run.
        systemd.services.default-power-profile = {
            description = "Select the ${profile} profile at boot";
            wantedBy = [ "graphical.target" ];
            after = [
                "multi-user.target"
                "power-profiles-daemon.service"
            ];
            requires = [ "power-profiles-daemon.service" ];
            serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
                ExecStart = "${pkgs.power-profiles-daemon}/bin/powerprofilesctl set ${profile}";
            };
        };
    };
}
