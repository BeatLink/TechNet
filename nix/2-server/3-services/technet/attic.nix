# Attic ##############################################################################################################################################
#
# Binary cache for the TechNet. A path built on one host is pushed here and substituted by the others rather than rebuilt, which matters most for the
# aarch64 hosts whose builds are otherwise measured in hours.
#
# Caches and tokens are created once by hand with `atticd-atticadm`, the same one-time-manual-step pattern as Trilium's ETAPI token.
#

{ config, pkgs, ... }:
{
    # RS256 key atticd signs its JWTs with; replacing it invalidates every token already handed out.
    sops.secrets.attic_env.sopsFile = "${config.technet.security.sops.path}/attic.yaml";

    # The module installs only the atticadm wrapper; creating caches and reading keys is the client's job.
    environment.systemPackages = [ pkgs.attic-client ];

    # Heimdall pushes too, so X-Nix's nightly builds of every host land in the cache rather than only in Heimdall's own store.
    technet.system.nix.attic.push.enable = true;

    # X-Nix's TechNet cache pushes each build with this host's token, as Heimdall's agent.
    sops.secrets.attic_push_token = {
        group = "x-nix-agent";
        mode = "0440";
    };

    services.atticd = {
        enable = true;
        environmentFile = config.sops.secrets.attic_env.path;
        settings = {
            listen = "127.0.0.1:9400";
            allowed-hosts = [ "attic.heimdall.technet" ];
            api-endpoint = "https://attic.heimdall.technet/";
            compression.type = "zstd";
            garbage-collection = {
                interval = "0s"; # Off: attic-gc.nix drains the backlog daily, since this one stops at 500 chunks and locks the database at every start

                # Without this the collector runs and deletes nothing, because the default is to keep every path forever. What the fleet actually
                # substitutes is the last couple of nixpkgs bumps, and the pool this sits on has no redundancy left to spare.
                default-retention-period = "30 days";
            };
        };
    };

    technet.services.nginx.vhosts.attic = {
        domain = "attic.heimdall.technet";
        port = 9400;
        extraConfig = {
            # A NAR upload is a single unbounded PUT, so it must neither be capped nor spooled to disk before atticd sees it.
            extraConfig = ''
                client_max_body_size 0;
                proxy_request_buffering off;
                # atticd answers only once a NAR is compressed and chunked onto the pool, which for a large CUDA library takes minutes, not 60s.
                proxy_read_timeout 30m;
                proxy_send_timeout 30m;
            '';
        };
    };

    # Without statistics SQLite scans every chunk on each dedup lookup, which starves atticd's one connection, so give it some at every start.
    # The index name is our own so an upstream migration adding one on nar_hash cannot collide with it.
    systemd.services.atticd.path = [ pkgs.sqlite ];
    systemd.services.atticd.preStart = ''
        db=/var/lib/atticd/server.db
        if [ -e "$db" ] && [ -n "$(sqlite3 "$db" "select name from sqlite_master where name = 'nar'")" ]; then
            sqlite3 "$db" 'create index if not exists "technet-nar-hash" on nar (nar_hash); analyze;'
        fi
    '';

    # Its own hand-made dataset with sync=disabled, because atticd syncs every commit on one SQLite connection and SMR syncs fail large uploads,
    # and recordsize=16K, so reading one 4K SQLite page does not decompress a whole 128K record.
    fileSystems."/Storage/Services/Attic" = {
        device = "data-pool-Heimdall/storage/attic";
        fsType = "zfs";
        options = [
            "zfsutil"
            "nofail"
        ];
        neededForBoot = true;
    };
    systemd.services.atticd.unitConfig.RequiresMountsFor = [ "/Storage/Services/Attic" ];

    # atticd keeps both its SQLite database and its chunk store in the state directory, so the whole thing lives in that dataset.
    #
    # The private path, not /var/lib/atticd: the service runs DynamicUser, so systemd owns /var/lib/private/atticd and leaves the shorter path as a
    # symlink to it. Binding over /var/lib/atticd instead makes systemd try to migrate a mountpoint and fail the unit with EBUSY.
    environment.persistence."/Storage/Services/Attic".directories = [ "/var/lib/private/atticd" ];

    # Cache contents are reproducible and large; the marker keeps X-Backups' `exclude_if_present` from pulling them into the repo.
    systemd.tmpfiles.settings."Attic" = {
        "/Storage/Services/Attic".d = {
            user = "root";
            group = "root";
            mode = "0755";
        };
        "/Storage/Services/Attic/.nobackup".f = {
            user = "root";
            group = "root";
            mode = "0644";
        };
    };
}
