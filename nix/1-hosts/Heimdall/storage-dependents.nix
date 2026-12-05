# Storage Dependents #################################################################################################################################
#
# The services on Heimdall that keep their state under /Storage, so none of them starts, or writes into the empty mountpoint, without the data pool.
#

{
    technet.filesystems.storage.dependents = [
        "atticd"
        "blockurl"
        "calibre-web-nextgen"
        "calibre-web-nextgen-auto-zipper"
        "calibre-web-nextgen-checksums"
        "calibre-web-nextgen-ingest"
        "calibre-web-nextgen-metadata"
        "calibre-web-nextgen-preview-cache"
        "esphome"
        "freshrss-config"
        "freshrss-updater"
        "frigate"
        "home-assistant"
        "jackett"
        "lnxlink"
        "matrix-synapse"
        "mautrix-discord"
        "mautrix-whatsapp"
        "pihole-ftl"
        "pihole-ftl-setup"
        "pihole-gravity"
        "postgresql"
        "qbittorrent"
        "radicale"
        "syncthing"
        "traccar"
        "trilium-server"
        "unbound"
        "unbound-root-hints"
        "vlc-audio"
        "x-backups"
        "x-monitor"
        "x-monitor-import-vigil-db"
    ];
}
