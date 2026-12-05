# Atuin ##############################################################################################################################################
#
# The PostgreSQL store behind Heimdall's Atuin server, which nix/5-modules/apps/shell/atuin.nix runs.
#

{ config, lib, ... }:
{
    config = lib.mkMerge [

        # Database ###################################################################################################################################
        {
            services.postgresql.dataDir = "/Storage/Services/PostgreSQL/${config.services.postgresql.package.psqlSchema}";

            # Its own hand-made dataset with recordsize=16K, so an 8K page write does not rewrite a whole 128K record.
            fileSystems."/Storage/Services/PostgreSQL" = {
                device = "data-pool-Heimdall/storage/postgresql";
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
        }
    ];
}
