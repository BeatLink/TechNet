# App Slices #########################################################################################################################################
#
# Gives the browser, the editor, each Claude Code session and the background apps a slice of their own, so a runaway is limited and killed alone.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.desktop.appSlices;

    scope_runner =
        name:
        pkgs.writeShellScript "${name}-scope" ''
            if [ -S "$XDG_RUNTIME_DIR/bus" ]; then
                exec ${pkgs.systemd}/bin/systemd-run --user --scope --quiet --collect --unit="app-${name}-$$" -- "$@"
            fi
            exec "$@"
        '';

    claude_scope = scope_runner "claude";

    firefox_scope = pkgs.writeShellScriptBin "firefox" ''
        exec ${scope_runner "firefox"} ${config.programs.firefox.finalPackage}/bin/firefox "$@"
    '';

    codium_scope = pkgs.writeShellScriptBin "codium" ''
        exec ${scope_runner "codium"} ${config.home-manager.users.beatlink.programs.vscodium.package}/bin/codium "$@"
    '';

    scope_slices = {
        "app-firefox-" = "browser.slice";
        "app-codium-" = "editor.slice";
        "app-claude-" = "agents.slice";
    };

    background_units = [
        "syncthing.service"
        "syncthingtray.service"
        "codex.service"
        "variety.service"
        "aw-server.service"
        "awatcher.service"
    ];
in
{
    options.technet.desktop.appSlices.enable =
        lib.mkEnableOption "per-app systemd user slices and scope wrappers for browser, editor, agents and background apps";

    config = lib.mkIf cfg.enable (
        lib.mkMerge [
            (lib.mkIf config.technet.apps.programming.vscodium.enable {
                technet.apps.programming.vscodium.userSettings."claudeCode.claudeProcessWrapper" = "${claude_scope}";
            })

            # Cinnamon starts the browser inside the desktop session's own group, so the command on the path moves it out first.
            (lib.mkIf config.programs.firefox.enable {
                environment.systemPackages = [ (lib.hiPrio firefox_scope) ];
            })

            (lib.mkIf config.technet.users.beatlink.enable {
                home-manager.users.beatlink =
                    { lib, ... }:
                    {
                        # Cinnamon moves the editor into its scope after it has started, so the helpers it had already forked stay in the session's group.
                        home.packages = lib.mkIf config.technet.apps.programming.vscodium.enable [
                            (lib.hiPrio codium_scope)
                        ];

                        systemd.user.slices = {
                            browser.Slice = {
                                MemoryHigh = "40%";
                                MemoryMax = "50%";
                            };

                            editor.Slice = {
                                MemoryHigh = "25%";
                                MemoryMax = "35%";
                            };

                            agents.Slice = {
                                MemoryHigh = "35%";
                                MemoryMax = "45%";
                                CPUWeight = 50;
                                IOWeight = 50;
                                ManagedOOMMemoryPressure = "kill";
                            };

                            background.Slice = {
                                CPUWeight = 20;
                                IOWeight = 20;
                            };
                        };

                        # A scope's name is only known once the desktop or the wrapper creates it, so its slice comes from a drop-in matching the name's prefix.
                        xdg.configFile = lib.mkMerge [
                            (lib.mapAttrs' (
                                prefix: slice:
                                lib.nameValuePair "systemd/user/${prefix}.scope.d/slice.conf" {
                                    text = ''
                                        [Scope]
                                        Slice=${slice}
                                        # The default stops the whole app when the kernel kills one of its processes.
                                        OOMPolicy=continue
                                    '';
                                }
                            ) scope_slices)

                            # A session's builds and tools run inside its scope, so this cap is the whole session's.
                            {
                                "systemd/user/app-claude-.scope.d/limits.conf".text = ''
                                    [Scope]
                                    MemoryHigh=6G
                                    MemoryMax=8G
                                '';
                            }

                            (lib.listToAttrs (
                                map (
                                    unit:
                                    lib.nameValuePair "systemd/user/${unit}.d/slice.conf" {
                                        text = ''
                                            [Service]
                                            Slice=background.slice
                                        '';
                                    }
                                ) background_units
                            ))
                        ];
                    };
            })
        ]
    );
}

