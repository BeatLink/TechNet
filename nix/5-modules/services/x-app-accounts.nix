# X-App Accounts #####################################################################################################################################
#
# Renames an X-App server's account in its accounts.db before the server starts, so the sessions, tokens, settings and second factor made under the
# old name follow the account file's new one. A token whose owner no longer exists is refused, so renaming only the account file cuts them all off.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    renames = config.technet.services.xAppAccounts.renames;

    # Moves every row of one account to its new name, skipping tables an older schema lacks and doing nothing once the move is made.
    renameScript =
        unit: rename:
        pkgs.writeShellScript "${unit}-rename-account" ''
            set -eu
            database=${lib.escapeShellArg rename.database}
            [ -f "$database" ] || exit 0
            from=${lib.escapeShellArg rename.from}
            to=${lib.escapeShellArg rename.to}
            tables=$(${lib.getExe pkgs.sqlite} "$database" "SELECT name FROM sqlite_master WHERE type = 'table' AND name LIKE 'account_%'")
            has() { printf '%s\n' "$tables" | grep -qx "$1"; }
            {
                echo "BEGIN;"
                if has account_users; then
                    echo "UPDATE account_users SET name = '$to' WHERE name = '$from' AND NOT EXISTS (SELECT 1 FROM account_users WHERE name = '$to');"
                fi
                if has account_sessions; then echo "UPDATE account_sessions SET name = '$to' WHERE name = '$from';"; fi
                if has account_tokens; then echo "UPDATE account_tokens SET owner = '$to' WHERE owner = '$from';"; fi
                if has account_prefs; then echo "UPDATE OR IGNORE account_prefs SET name = '$to' WHERE name = '$from';"; fi
                echo "COMMIT;"
            } | ${lib.getExe pkgs.sqlite} "$database"
        '';
in
{
    options.technet.services.xAppAccounts.renames = lib.mkOption {
        default = { };
        description = "Accounts to rename in an X-App server's accounts.db, keyed by the server's systemd unit.";
        type = lib.types.attrsOf (
            lib.types.submodule {
                options = {
                    database = lib.mkOption {
                        type = lib.types.str;
                        description = "The accounts.db, as the unit sees it.";
                    };
                    from = lib.mkOption {
                        type = lib.types.str;
                        default = "admin";
                        description = "The account's old name; an accounts file line holding only a hash is named admin.";
                    };
                    to = lib.mkOption {
                        type = lib.types.str;
                        default = "beatlink";
                        description = "The name the accounts file now gives it.";
                    };
                };
            }
        );
    };

    config.systemd.services = lib.mapAttrs (unit: rename: {
        serviceConfig.ExecStartPre = lib.mkBefore [ "${renameScript unit rename}" ];
    }) renames;
}
