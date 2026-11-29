{
    config,
    inputs,
    pkgs,
    ...
}:
let
    # LMMS is set to its JACK backend, so it needs PipeWire's libjack the way pw-jack provides it.
    lmms = pkgs.symlinkJoin {
        name = "lmms-pw-jack";
        paths = [ pkgs.lmms ];
        nativeBuildInputs = [ pkgs.makeWrapper ];
        postBuild = ''
            wrapProgram $out/bin/lmms --prefix LD_LIBRARY_PATH : ${config.services.pipewire.package.jack}/lib
        '';
    };
    halon = inputs.halon.packages.${pkgs.stdenv.hostPlatform.system};
    halonLmms = halon.halon-lmms-theme;
    theme = "${halonLmms}/share/lmms/themes/Halon-Light";
in
{
    environment = {
        systemPackages = [ lmms ];

        # LMMS_THEME_PATH only reaches the style sheet; the artwork resolves against the theme
        # directory recorded in .lmmsrc.xml, which is why the theme also lives at a stable path
        sessionVariables.LMMS_THEME_PATH = theme;

        # Nixos Impermanence is used instead of Home Manager impermanence as the latter does not allow bind mounts, only symlinks
        # LMMS does NOT like symlinks for its configuration file apparently.
        persistence."/Storage/Apps/Fun/LMMS" = {
            enable = true;
            hideMounts = true;
            users.beatlink = {
                files = [
                    ".lmmsrc.xml"
                ];
            };
        };
    };

    # LMMS rewrites .lmmsrc.xml wholesale, so the theme directory is set once by hand under
    # Edit -> Settings -> Paths and has to point somewhere that survives a rebuild
    home-manager.users.beatlink.xdg.dataFile."lmms/themes/Halon".source = theme;
}
