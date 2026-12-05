# Shell Users ########################################################################################################################################
#
# The accounts the shell modules set up. Each user module, root's included, adds its own account. Root keeps its state under /persistent;
# every other user persists through Home Manager under /Storage/Apps/System, which holds one user's state per application.
#

{ lib, ... }:
{
    options.technet.apps.shell.users = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Accounts that get the TechNet shell.";
    };
}
