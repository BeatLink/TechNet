# LMMS ###############################################################################################################################################

{
    config,
    inputs,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.fun.lmms;
    halon = inputs.halon.packages.${pkgs.stdenv.hostPlatform.system};
    theme = "${halon.halon-lmms-theme}/share/lmms/themes/Halon-Light";
in
{
    options.technet.apps.fun.lmms.enable = lib.mkEnableOption "LMMS digital audio workstation";

    config = lib.mkIf cfg.enable {
        environment = {
            systemPackages = [ pkgs.lmms ];

            # LMMS_THEME_PATH only reaches the style sheet; the artwork resolves against the theme
            # directory recorded in .lmmsrc.xml, which is why the theme also lives at a stable path
            sessionVariables.LMMS_THEME_PATH = theme;

            # Nixos Impermanence is used instead of Home Manager impermanence as the latter does not allow bind mounts, only symlinks
            # LMMS does NOT like symlinks for its configuration file apparently.
            persistence."/Storage/Apps/Fun/LMMS" = {
                enable = true;
                hideMounts = true;
                users.beatlink.files = [ ".lmmsrc.xml" ];
            };
        };

        home-manager.users.beatlink.xdg.dataFile."lmms/themes/Halon".source = theme;
    };
}
