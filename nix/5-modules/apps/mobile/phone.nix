# Mobile Phone (GNOME Calls + callaudiod) ############################################################################################################

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.mobile.phone;

    # Guard NULL info->active_port dereferences in callaudiod and apply speaker profile patch.
    callaudiod = pkgs.callaudiod.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [
            ../../../4-platforms/devices/pinephone/patches/callaudiod-speaker-profile.patch
        ];

        postPatch = (old.postPatch or "") + ''
            substituteInPlace src/cad-pulse.c \
                --replace-fail \
                    "info->active_port->name" \
                    "(info->active_port ? info->active_port->name : NULL)"
        '';
    });
in
{
    options.technet.apps.mobile.phone.enable =
        lib.mkEnableOption "GNOME Calls, ModemManager quick-suspend-resume, and patched callaudiod";

    config = lib.mkIf cfg.enable {
        programs.calls.enable = true;

        systemd.services.ModemManager.serviceConfig.ExecStart = [
            "" # clear ExecStart from upstream unit file.
            "${config.networking.modemmanager.package}/sbin/ModemManager --test-quick-suspend-resume"
        ];

        environment.systemPackages = [ callaudiod ];
    };
}
