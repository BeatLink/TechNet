# Journal ############################################################################################################################################
#
# Keeps the journal on disk and syncs it every few seconds, so the lines before a freeze or power loss survive it.
#

{ config, lib, ... }:
{
    options.technet.system.journal.frequentSync.enable =
        lib.mkEnableOption "a persistent journal synced every 5 seconds instead of every 5 minutes";

    config = lib.mkIf config.technet.system.journal.frequentSync.enable {
        services.journald.settings.Journal = {
            Storage = "persistent";
            SyncIntervalSec = "5s";
        };
    };
}
