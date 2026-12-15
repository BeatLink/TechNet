# Git ################################################################################################################################################
#
# Version control system for beatlink, using the plain build (no git gui, gitk or git svn).
#

{
    config,
    lib,
    pkgs,
    ...
}:
{
    options.technet.apps.programming.git.enable = lib.mkEnableOption "git for beatlink";

    config = lib.mkIf config.technet.apps.programming.git.enable {
        home-manager.users.beatlink.programs.git = {
            enable = true;
            settings = {
                user = {
                    email = "47278150+BeatLink@users.noreply.github.com";
                    name = "BeatLink";
                };
                core = {
                    autocrlf = "input";
                };
                gpg.ssh.allowedSignersFile = "${../../../6-lib/allowed-signers}";
            };
            signing.format = lib.mkDefault null;
            package = pkgs.git;
        };
    };
}
