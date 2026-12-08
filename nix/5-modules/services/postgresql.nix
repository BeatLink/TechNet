# PostgreSQL #########################################################################################################################################
#
# Shared PostgreSQL data directory under /Storage/Services/PostgreSQL, optionally backed by a dedicated ZFS dataset.
#

{ config, lib, ... }:
let
    cfg = config.technet.services.postgresql;
in
{
    options.technet.services.postgresql = {
        enable = lib.mkEnableOption "PostgreSQL data directory under /Storage/Services/PostgreSQL";

        zfsDataset = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Optional dedicated ZFS dataset (e.g. recordsize=16K) mounted at /Storage/Services/PostgreSQL.";
        };
    };

    config = lib.mkIf cfg.enable {
        technet.filesystems.storage.dependents = [ "postgresql" ];
        services.postgresql.dataDir = "/Storage/Services/PostgreSQL/${config.services.postgresql.package.psqlSchema}";

        # Its own hand-made dataset with recordsize=16K, so an 8K page write does not rewrite a whole 128K record.
        fileSystems."/Storage/Services/PostgreSQL" = lib.mkIf (cfg.zfsDataset != null) {
            device = cfg.zfsDataset;
            fsType = "zfs";
            options = [
                "zfsutil"
                "nofail"
            ];
        };

        systemd.tmpfiles.settings."PostgreSQL" = {
            "/Storage/Services/PostgreSQL".d = {
                user = "postgres";
                group = "postgres";
                mode = "0750";
            };
            "${config.services.postgresql.dataDir}".d = {
                user = "postgres";
                group = "postgres";
                mode = "0750";
            };
        };
    };
}
