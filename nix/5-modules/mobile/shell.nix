# Shell: X-DE under river on the GPU, and Phosh, both installed; technet.phone.shell picks the one started at boot
#
# Starting either by hand stops the other, so `systemctl start phosh` is the way back without a switch.
# X-DE has no idle handling yet, so swayidle blanks and suspends while it runs; logind's idle action would suspend a session that sets no idle hint.
#

{
    config,
    lib,
    pkgs,
    inputs,
    ...
}:
let
    cfg = config.technet.phone;
    xDe = cfg.shell == "x-de";
in
{
    imports = [ inputs.x-de.nixosModules.default ];

    options.technet.phone = {
        enable = lib.mkEnableOption "TechNet mobile phone shell and system stack";

        shell = lib.mkOption {
            type = lib.types.enum [
                "x-de"
                "phosh"
            ];
            default = "x-de";
            description = "The phone's shell started at boot.";
        };
    };

    config = lib.mkIf cfg.enable {
        technet.desktop.dconf.roots = [ ./dconf ];

        services.x-nix-agent.switchCommands = lib.mkIf config.technet.services.xNix.agent.enable {
            healthCommands.shell = "systemctl is-active --quiet x-de.service || systemctl is-active --quiet phosh.service";
            postSwitch.shell = "systemctl is-active -q x-de.service || systemctl is-active -q phosh.service || (systemctl restart x-de.service || systemctl restart phosh.service)";
        };

        # X-DE #######################################################################################################################################
        services.x-de = {
            enable = true;
            device = "phone";
            user = "beatlink";
            # river starts every output at scale 1, and X-DE's phone layout is drawn for 360 by 720
            initExtra = ''
                ${lib.getExe pkgs.wlr-randr} --output DSI-1 --scale 2
                ${lib.getExe pkgs.swayidle} -w \
                    timeout 120 '${lib.getExe pkgs.wlopm} --off "*"' resume '${lib.getExe pkgs.wlopm} --on "*"' \
                    timeout 300 'systemctl suspend' &
            '';
        };

        systemd.services.x-de = {
            wantedBy = lib.mkIf (!xDe) (lib.mkForce [ ]);
            conflicts = [ "phosh.service" ];
            # Restart X-DE in one step instead of stopping it for the whole switch.
            stopIfChanged = false;
        };

        services.logind.settings.Login.IdleAction = lib.mkIf xDe (lib.mkForce "ignore");

        # Phosh ######################################################################################################################################
        services.desktopManager.phosh = {
            enable = true;
            user = "beatlink";
            group = "beatlink";
            # Written out by hand because the module's output options have no drm-panel-orientation, which starts phoc sideways in the case
            phocConfig = ''
                [core]
                xwayland = false

                [output:DSI-1]
                mode = 720x1440
                scale = 1.5
                drm-panel-orientation = true

                [output:HDMI-A-1]
                mode = 1920x1080
                scale = 1

                [cursor]
                theme = default
            '';
        };

        systemd.services.phosh = {
            wantedBy = lib.mkIf xDe (lib.mkForce [ ]);
            conflicts = [ "x-de.service" ];
            # Start the session only once home-manager has linked the user's units.
            after = [ "systemd-user-sessions.service" ];
            # Restart phosh in one step instead of stopping it for the whole switch.
            stopIfChanged = false;
        };

        environment.systemPackages = [
            pkgs.phosh-mobile-settings
            pkgs.foot
        ];
    };
}
