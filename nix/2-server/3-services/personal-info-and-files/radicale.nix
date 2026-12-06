# Radicale
#
# Radicale is a lightweight contacts and calendar manager for TechNet.
#
# Features
#   - Contacts
#   - Calendar
#   - Tasks
#

{
    pkgs,
    inputs,
    config,
    ...
}:
{
    users.users.radicale.uid = 987;
    users.groups.radicale.gid = 985;
    # Owned by `x-monitor`, not `x-monitor-access`, unlike the probe credentials that
    # are read on the target host over SSH. X-Monitor's HTTP-style plugins resolve
    # `password_command` on the X-Monitor host itself at plugin construction --
    # a probe's ssh_config routes the request, not the password lookup -- so
    # this is read by x-monitor.service, which runs as `x-monitor`. Owning it
    # `x-monitor-access` made every PROPFIND probe send an empty password and fail
    # authentication every 10 minutes.
    #
    # radicale-x-monitor-htpasswd reads it via LoadCredential, which systemd
    # resolves as root before dropping to the radicale user, so that side is
    # unaffected by the owner.
    sops.secrets.radicale_x_monitor_password = {
        sopsFile = "${config.technet.security.sops.path}/radicale.yaml";
        owner = "x-monitor";
    };

    services.radicale = {
        enable = true;
        settings = {
            server = {
                hosts = [ "127.0.0.1:5232" ];
            };
            auth = {
                type = "htpasswd";
                htpasswd_filename = "/Storage/Services/Radicale/data/users";
                htpasswd_encryption = "bcrypt";
            };
            storage = {
                filesystem_folder = "/Storage/Services/Radicale/data/collections";
            };
        };
    };

    systemd.tmpfiles.settings."Radicale"."/Storage/Services/Radicale" = {
        d = {
            user = "radicale";
            group = "radicale";
            mode = "0750";
        };
        Z = {
            user = "radicale";
            group = "radicale";
            mode = "0750";
        };
    };

    # The htpasswd file is otherwise unmanaged by Nix (the real beatlink
    # login was added once by hand), so this only ever touches the single
    # `x-monitor` line — idempotent, and never overwrites the file wholesale.
    # Runs after radicale's tmpfiles rule so the parent directory exists,
    # and before radicale.service so an empty file is never read as "no
    # collections" (Radicale creates the file itself if absent, but this
    # keeps the ordering explicit rather than relying on that).
    systemd.services.radicale-x-monitor-htpasswd = {
        description = "Provision X-Monitor's Radicale probe account";
        before = [ "radicale.service" ];
        wantedBy = [ "radicale.service" ];
        serviceConfig = {
            Type = "oneshot";
            User = "radicale";
            Group = "radicale";
            LoadCredential = "x_monitor_password:${config.sops.secrets.radicale_x_monitor_password.path}";
        };
        script = ''
            ${pkgs.apacheHttpd}/bin/htpasswd -bB \
                /Storage/Services/Radicale/data/users \
                x-monitor "$(cat "$CREDENTIALS_DIRECTORY/x_monitor_password")"
        '';
    };

    technet.services.nginx.vhosts.radicale = {
        domain = "radicale.heimdall.technet";
        port = 5232;
    };
}
