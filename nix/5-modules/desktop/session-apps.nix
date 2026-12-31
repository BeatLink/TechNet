# Session Apps #######################################################################################################################################
#
# Runs long-lived desktop apps as user services started with the display, and points their menu entries, and commands where a package is given, at it.
# A service app behaves like any other app: it is not restarted when it exits or crashes, and its launcher starts it again.
#
{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.desktop.apps;

    launcher =
        name: app: if app.connectRaises then raisingLauncher name app else handOffLauncher name app;

    # Wraps launch.sh, which never starts a second copy, with the app's own values.
    raisingLauncher =
        name: app:
        pkgs.writeShellScript "${name}-launch" ''
            PATH=${
                lib.makeBinPath [
                    pkgs.coreutils
                    pkgs.libnotify
                    pkgs.socat
                    pkgs.systemd
                ]
            }:$PATH
            unit=${lib.escapeShellArg "${name}.service"}
            description=${lib.escapeShellArg app.description}
            command=${lib.escapeShellArg app.command}
            socket="${app.socket}"
            environment=(${
                lib.escapeShellArgs (lib.mapAttrsToList (name: value: "${name}=${value}") app.launcherEnvironment)
            })
            print_options=(${lib.escapeShellArgs app.printOptions})
            running_options=(${lib.escapeShellArgs app.runningOptions})
            separate_options=(${lib.escapeShellArgs app.separateOptions})
            source ${./session-apps/launch.sh}
        '';

    # Starts the app's service if it is down, then hands the launch to the running copy.
    handOffLauncher =
        name: app:
        pkgs.writeShellScript "${name}-launch" ''
            unit=${lib.escapeShellArg "${name}.service"}
            if ! ${pkgs.systemd}/bin/systemctl --user is-active --quiet "$unit"; then
                ${pkgs.systemd}/bin/systemctl --user start "$unit" || exit 1
                ${
                    if app.socket == null then
                        "exit 0"
                    else
                        ''
                            ready=1
                            for _ in $(${pkgs.coreutils}/bin/seq 50); do
                                if ${pkgs.socat}/bin/socat -u /dev/null UNIX-CONNECT:"${app.socket}" 2>/dev/null; then
                                    ready=0
                                    break
                                fi
                                ${pkgs.coreutils}/bin/sleep 0.2
                            done
                            [ "$ready" = 0 ] || exit 1
                        ''
                }
            fi
            exec ${lib.escapeShellArg app.command} "$@"
        '';

    # Links everything the package installs, with the app's command replaced by its launcher.
    launchedPackage =
        name: app:
        pkgs.symlinkJoin {
            name = "${name}-launched";
            paths = map (output: app.package.${output}) (app.package.meta.outputsToInstall or [ "out" ]);
            postBuild = ''
                rm $out/bin/${baseNameOf app.command}
                ln -s ${launcher name app} $out/bin/${baseNameOf app.command}
            '';
        };

    # Copies the package's desktop entry with every Exec of the app's binary pointed at its launcher.
    desktopEntry =
        name: app:
        pkgs.runCommand "${name}-desktop-entry" { } ''
            ${pkgs.gawk}/bin/awk -v bin=${lib.escapeShellArg (baseNameOf app.command)} -v launcher=${launcher name app} '
                /^Exec=/ {
                    n = split(substr($1, 6), parts, "/")
                    if (parts[n] == bin) $1 = "Exec=" launcher
                }
                { print }
            ' ${lib.escapeShellArg app.desktopFile} > $out
            ${pkgs.gnugrep}/bin/grep -q '^Exec=${launcher name app}' $out || {
                echo "no Exec in ${app.desktopFile} runs ${baseNameOf app.command}" >&2
                exit 1
            }
        '';
in
{
    options.technet.desktop.apps = lib.mkOption {
        default = { };
        description = "Desktop apps run as user services, keyed by unit name.";
        type = lib.types.attrsOf (
            lib.types.submodule {
                options = {
                    description = lib.mkOption {
                        type = lib.types.str;
                        description = "The unit's description.";
                    };
                    command = lib.mkOption {
                        type = lib.types.str;
                        description = "Absolute path of the app's binary, which the service runs and the launcher hands off to.";
                    };
                    args = lib.mkOption {
                        type = lib.types.listOf lib.types.str;
                        default = [ ];
                        description = "Arguments only the service passes, such as starting hidden.";
                    };
                    desktopFile = lib.mkOption {
                        type = lib.types.nullOr lib.types.path;
                        default = null;
                        description = "The package's desktop entry, shadowed by a copy that launches through the service.";
                    };
                    autostart = lib.mkOption {
                        type = lib.types.bool;
                        default = true;
                        description = "Whether the service starts with the display; without it the app runs only once its launcher starts it.";
                    };
                    socket = lib.mkOption {
                        type = lib.types.nullOr lib.types.str;
                        default = null;
                        description = "Socket the running copy takes hand-offs on, expanded by the shell; without one a launch that starts the service drops its arguments.";
                    };
                    connectRaises = lib.mkOption {
                        type = lib.types.bool;
                        default = false;
                        description = "Whether connecting to the socket raises the running copy; its launcher then never starts a second one.";
                    };
                    launcherEnvironment = lib.mkOption {
                        type = lib.types.attrsOf lib.types.str;
                        default = { };
                        description = "Variables the launcher and the binary it hands off to run with, whatever the caller has set; read with connectRaises.";
                    };
                    package = lib.mkOption {
                        type = lib.types.nullOr lib.types.package;
                        default = null;
                        description = "Package installed for the user with the app's command replaced by the launcher.";
                    };
                    printOptions = lib.mkOption {
                        type = lib.types.listOf lib.types.str;
                        default = [ ];
                        description = "Options that only print and exit, passed straight to the binary; read with connectRaises.";
                    };
                    runningOptions = lib.mkOption {
                        type = lib.types.listOf lib.types.str;
                        default = [ ];
                        description = "Options that act on a running copy only, so the service is not started for them; read with connectRaises.";
                    };
                    separateOptions = lib.mkOption {
                        type = lib.types.listOf lib.types.str;
                        default = [ ];
                        description = "Options that ask for a separate copy, which the launcher refuses; read with connectRaises.";
                    };
                };
            }
        );
    };

    config = lib.mkIf (cfg != { }) {
        home-manager.users.beatlink = {
            systemd.user.services = lib.mapAttrs (name: app: {
                Unit = {
                    Description = app.description;
                    PartOf = [ "graphical-session.target" ];
                    Requires = [ "display.target" ];
                    After = [ "display.target" ];
                };
                Service.ExecStart = lib.escapeShellArgs ([ app.command ] ++ app.args);
                Install.WantedBy = lib.optional app.autostart "display.target";
            }) cfg;

            home.packages = lib.mapAttrsToList launchedPackage (
                lib.filterAttrs (_: app: app.package != null) cfg
            );

            xdg.dataFile = lib.mapAttrs' (
                name: app:
                lib.nameValuePair "applications/${builtins.unsafeDiscardStringContext (baseNameOf app.desktopFile)}"
                    { source = desktopEntry name app; }
            ) (lib.filterAttrs (_: app: app.desktopFile != null) cfg);
        };
    };
}
