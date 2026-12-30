# Agent Containers ###################################################################################################################################
#
# One NixOS container per coding agent, each shown in the window of a compositor of its own. It reaches the internet, its own home and the listed
# project folders, and nothing else of this host. What it does not protect against is in docs/odin.md.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    all = config.technet.apps.programming.agentContainers;
    containers = lib.filterAttrs (_: container: container.enable) all;
    names = lib.attrNames containers;

    owner = config.users.users.beatlink;
    owner_ids = {
        uid = owner.uid;
        gid = config.users.groups.${owner.group}.gid;
    };

    interface = name: "ve-${name}";
    window_target = "/run/window";
    window_folder = name: "/run/user/${toString owner.uid}/agent-containers/${name}";
    credentials_folder = "/run/agent-credentials";
    github_tokens_target = "/run/agent-github-tokens";
    github_tokens_dir = name: "${github_tokens_target}/${name}";

    # Programs on this host ##########################################################################################################################

    # Xwayland would run here and not in the container
    compositor = pkgs.labwc.overrideAttrs (old: {
        mesonFlags = map (
            flag: lib.replaceStrings [ "-Dxwayland=enabled" ] [ "-Dxwayland=disabled" ] flag
        ) old.mesonFlags;
    });

    compositor_settings = pkgs.linkFarm "agent-container-window" {
        "rc.xml" = ./window/rc.xml;
        "menu.xml" = ./window/menu.xml;
    };

    prepare_container = pkgs.writeShellScript "prepare-agent-container" ''
        export PATH=${lib.makeBinPath [ pkgs.util-linux ]}
        exec ${pkgs.python3}/bin/python3 -I ${./prepare_container.py} "$@"
    '';

    token_programs = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.unions [
            ./mint_github_tokens.py
            ./prepare_container.py
        ];
    };

    agent_container = pkgs.writeShellApplication {
        name = "agent-container";
        runtimeInputs = [
            pkgs.coreutils
            pkgs.gawk
            pkgs.gnugrep
            pkgs.libnotify
            pkgs.systemd
            pkgs.wl-clipboard
            pkgs.wmctrl
            pkgs.xclip
            pkgs.xprop
        ];
        runtimeEnv = {
            KNOWN_CONTAINERS = lib.concatStringsSep " " names;
            COMPOSITOR = lib.getExe compositor;
            COMPOSITOR_SETTINGS = "${compositor_settings}";
            KEYBOARD_LAYOUT = config.services.xserver.xkb.layout;
        };
        text = lib.readFile ./agent_container.sh;
    };

    menu_entry =
        name: verb: title: icon:
        pkgs.makeDesktopItem {
            name = "agent-container-${name}-${verb}";
            desktopName = title;
            exec = "agent-container ${verb} ${name}";
            inherit icon;
            startupWMClass = "agent-${name}";
            categories = [ "Development" ];
        };

    menu_entries =
        name: container:
        let
            inherit (container) label;
        in
        [
            (menu_entry name "start" "${label} (container)" container.icon)
            (menu_entry name "stop" "${label}: stop the container" "process-stop")
            (menu_entry name "paste-in" "${label}: send my clipboard in" "edit-paste")
            (menu_entry name "copy-out" "${label}: take its clipboard out" "edit-copy")
        ];

    # Firewall #######################################################################################################################################

    chain = "agent-containers";

    closed_networks = [
        "0.0.0.0/8"
        "10.0.0.0/8"
        "100.64.0.0/10"
        "127.0.0.0/8"
        "169.254.0.0/16"
        "172.16.0.0/12"
        "192.0.0.0/24"
        "192.168.0.0/16"
        "198.18.0.0/15"
        "224.0.0.0/4"
        "240.0.0.0/4"
    ];

    forward_rules = name: container: ''
        -A ${chain}-forward -o ${interface name} -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
        -A ${chain}-forward -o ${interface name} -j DROP
        -A ${chain}-forward -i ${interface name} ! -s ${container.address} -j DROP
        ${lib.concatMapStringsSep "\n" (
            network: "-A ${chain}-forward -i ${interface name} -d ${network} -j DROP"
        ) closed_networks}
        -A ${chain}-forward -i ${interface name} -j ACCEPT
    '';

    per_container = function: lib.concatStrings (lib.mapAttrsToList function containers);

    # Each chain is replaced in one step, so a reload never leaves a running container without its rules
    firewall_commands = ''
        set -e
        iptables-restore --wait --noflush <<'RULES'
        *filter
        :${chain}-input - [0:0]
        :${chain}-forward - [0:0]
        ${per_container (name: _: "-A ${chain}-input -i ${interface name} -j DROP\n")}
        ${per_container forward_rules}
        -A ${chain}-forward -i virbr+ -j RETURN
        -A ${chain}-forward -m conntrack --ctstate NEW -j DROP
        COMMIT
        *nat
        :${chain}-nat - [0:0]
        ${per_container (_: container: "-A ${chain}-nat -s ${container.address} -j MASQUERADE\n")}
        COMMIT
        RULES
        ip6tables-restore --wait --noflush <<'RULES'
        *filter
        :${chain}-input - [0:0]
        :${chain}-forward - [0:0]
        ${per_container (
            name: _: ''
                -A ${chain}-input -i ${interface name} -j DROP
                -A ${chain}-forward -i ${interface name} -j DROP
                -A ${chain}-forward -o ${interface name} -j DROP
            ''
        )}
        COMMIT
        RULES
        for rule in "INPUT -j ${chain}-input" "FORWARD -j ${chain}-forward"; do
            for tool in iptables ip6tables; do
                $tool --wait --check $rule 2> /dev/null || $tool --wait --insert $rule
            done
        done
        iptables --wait --table nat --check POSTROUTING -j ${chain}-nat 2> /dev/null ||
            iptables --wait --table nat --append POSTROUTING -j ${chain}-nat
        sysctl --write net.ipv4.ip_forward=1
    '';

    firewall_stop_commands = ''
        for link in ${lib.concatMapStringsSep " " interface names}; do
            if [ -e "/sys/class/net/$link" ]; then
                echo "Kept: $link belongs to a running container"
                exit 0
            fi
        done
        for part in input forward; do
            ip46tables --delete "''${part^^}" -j ${chain}-$part || true
            ip46tables --flush ${chain}-$part || true
            ip46tables --delete-chain ${chain}-$part || true
        done
        iptables --table nat --delete POSTROUTING -j ${chain}-nat || true
        iptables --table nat --flush ${chain}-nat || true
        iptables --table nat --delete-chain ${chain}-nat || true
        # libvirt's networks need forwarding too
        compgen -G "/sys/class/net/virbr*" > /dev/null || sysctl --write net.ipv4.ip_forward=0
    '';

    ip46tables = ''
        ip46tables() {
            iptables --wait "$@"
            ip6tables --wait "$@"
        }
    '';

    # Container units ################################################################################################################################

    start_settings =
        name: container:
        pkgs.writers.writeJSON "agent-container-${name}.json" (
            {
                owner = owner_ids;
                inherit (container) userRangeStart projects hiddenNames;
                root = "/var/lib/nixos-containers/${name}";
                home = owner.home;
                homeSource = "${container.persistenceRoot}${owner.home}";
                readOnlyInHome = container.readOnlyInHome;
                windowFolder = window_folder name;
                windowTarget = window_target;
                extraProjectsFile = "${window_folder name}.shares";
                inherit (container) privateProjectsFile;
                credentials =
                    lib.optionalAttrs (container.signingKeyFile != null) { signing_key = container.signingKeyFile; }
                    // lib.optionalAttrs (container.githubTokenFile != null) {
                        github_token = container.githubTokenFile;
                    };
            }
            // lib.optionalAttrs container.githubApp.enable {
                githubTokenDir = github_tokens_dir name;
                inherit (container.githubApp) privateInstallationsFile;
            }
        );

    container_unit = name: container: {
        path = [ pkgs.iptables ];
        wants = [
            "agent-containers-firewall.service"
        ]
        ++ lib.optional container.githubApp.enable "agent-github-tokens-${name}.service";
        after = [
            "agent-containers-firewall.service"
        ]
        ++ lib.optional container.githubApp.enable "agent-github-tokens-${name}.service";

        # The module declares the same array further down without emptying it, and passes it to systemd-nspawn quoted, unlike its own bind mounts
        script = lib.mkBefore ''
            iptables --wait --check INPUT -j ${chain}-input
            iptables --wait --check FORWARD -j ${chain}-forward
            ip6tables --wait --check INPUT -j ${chain}-input
            ip6tables --wait --check FORWARD -j ${chain}-forward
            iptables --wait --check ${chain}-input -i ${interface name} -j DROP

            mkdir -p "$root" /nix/var/nix/db /nix/var/nix/daemon-socket
            ${prepare_container} ${start_settings name container} /run/agent-container/flags
            declare -a extraFlags
            mapfile -d "" -t extraFlags < /run/agent-container/flags
        '';

        postStart = lib.mkAfter ''
            leader=$(machinectl show "$INSTANCE" --property=Leader --value)
            read -r _ range_start _ < "/proc/$leader/uid_map"
            if [[ "$range_start" != ${toString container.userRangeStart} ]]; then
                echo "Stopped: the container runs as other users ($range_start) than its folders are mapped to"
                exit 1
            fi
        '';

        serviceConfig = {
            MemoryHigh = container.memoryHigh;
            MemoryMax = container.memoryMax;
            Restart = lib.mkForce "no"; # A container that starts again by itself would have no window
            # Hides this host's Nix daemon, database, profiles and garbage collector roots, which the container could use or write as host root
            TemporaryFileSystem = [
                "/nix/var/nix:mode=0755,nosuid,nodev"
                "/var/lib/nixos-containers:mode=0755,nosuid,nodev"
                "/run/agent-container:mode=0700,nosuid,nodev"
            ];
        };
        unitConfig.RequiresMountsFor = map (path: ''"${path}"'') (
            [
                container.persistenceRoot
                container.privateProjectsFile
            ]
            ++ container.projects
        );
    };

    # Inside a container #############################################################################################################################

    # A link opened by a program lands on the container's clipboard, since there is no browser in here
    open_link = pkgs.writeShellScriptBin "agent-open-link" ''
        printf '%s' "$1" | ${pkgs.wl-clipboard}/bin/wl-copy
        exec ${pkgs.zenity}/bin/zenity --info --title="Link copied" --width=500 --no-markup \
            --text="Use \"take its clipboard out\" in the desktop's menu, then paste the link into the browser there: $1"
    '';

    git_credential_helper =
        container:
        pkgs.writeShellScript "agent-git-credential" (
            if container.githubApp.enable then
                ''
                    [ "$1" = get ] || exit 0
                    owner=""
                    while IFS='=' read -r k v; do
                        [ -z "$k" ] && break
                        if [ "$k" = path ]; then
                            owner=$(printf '%s' "$v" | cut -d/ -f1 | tr '[:upper:]' '[:lower:]')
                        fi
                    done
                    token_file="${github_tokens_target}/$owner"
                    if [ -z "$owner" ] || [ ! -r "$token_file" ]; then
                        token_file="${github_tokens_target}/${lib.toLower container.githubApp.defaultOwner}"
                    fi
                    [ -r "$token_file" ] || exit 1
                    echo username=x-access-token
                    printf 'password='
                    cat "$token_file"
                ''
            else
                ''
                    [ "$1" = get ] || exit 0
                    echo username=x-access-token
                    printf 'password='
                    cat ${credentials_folder}/github_token
                ''
        );

    gh_package =
        container:
        if container.githubApp.enable then
            pkgs.writeShellScriptBin "gh" ''
                if [ -z "''${GH_TOKEN-}" ] && [ -z "''${GITHUB_TOKEN-}" ]; then
                    owner=""
                    prev=""
                    for arg in "$@"; do
                        case "$prev" in
                            -R|--repo)
                                owner=$(printf '%s' "$arg" | sed -E 's#^(https?://github\.com/|github\.com/)##' | cut -d/ -f1 | tr '[:upper:]' '[:lower:]')
                                break
                                ;;
                        esac
                        case "$arg" in
                            --repo=*)
                                owner=$(printf '%s' "''${arg#--repo=}" | sed -E 's#^(https?://github\.com/|github\.com/)##' | cut -d/ -f1 | tr '[:upper:]' '[:lower:]')
                                break
                                ;;
                        esac
                        prev="$arg"
                    done
                    if [ -z "$owner" ] && url=$(${pkgs.git}/bin/git remote get-url origin 2>/dev/null); then
                        owner=$(printf '%s' "$url" | sed -E 's#^(https?://github\.com/|ssh://git@github\.com/|git@github\.com:)##' | cut -d/ -f1 | tr '[:upper:]' '[:lower:]')
                    fi
                    token_file="${github_tokens_target}/$owner"
                    if [ -z "$owner" ] || [ ! -r "$token_file" ]; then
                        token_file="${github_tokens_target}/${lib.toLower container.githubApp.defaultOwner}"
                    fi
                    if [ -r "$token_file" ]; then
                        GH_TOKEN=$(tr -d '\r\n' < "$token_file")
                        export GH_TOKEN
                    fi
                fi
                exec ${pkgs.gh}/bin/gh "$@"
            ''
        else
            pkgs.gh;

    github_token_settings =
        name: container:
        pkgs.writers.writeJSON "agent-github-tokens-${name}.json" {
            owner = owner_ids;
            folder = github_tokens_dir name;
            inherit (container.githubApp) appId installations privateInstallationsFile;
        };

    github_token_service = name: container: {
        description = "Mint GitHub App installation tokens for the ${name} container";
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        path = [ pkgs.openssl ];
        unitConfig.WantsMountsFor = ''"${container.githubApp.privateInstallationsFile}"''; # The tokens of public entries do not need that mount
        serviceConfig = {
            Type = "oneshot";
            LoadCredential = "key:${container.githubApp.privateKeyFile}";
            ExecStart = "${pkgs.python3}/bin/python3 -s -E ${token_programs}/mint_github_tokens.py ${github_token_settings name container}";
        };
    };

    inside =
        container:
        { lib, ... }:
        {
            nixpkgs.pkgs = pkgs;
            system.stateVersion = lib.trivial.release; # The root is empty at every start, so there is no state to keep apart
            time.timeZone = config.time.timeZone;
            i18n.defaultLocale = config.i18n.defaultLocale;
            fonts.packages = config.fonts.packages;
            documentation.enable = false;

            # No builds, and no way to become root
            nix.enable = false;
            security.sudo.enable = false;
            users.mutableUsers = false;
            users.allowNoPasswordLogin = true;

            users.groups.${owner.group}.gid = owner_ids.gid;
            users.users.beatlink = {
                isNormalUser = true;
                inherit (owner_ids) uid;
                inherit (owner) group home;
                homeMode = "700";
            };

            services.journald.settings.Journal = {
                Storage = "volatile";
                RuntimeMaxUse = "64M";
            };

            # Network --------------------------------------------------------------------------------------------------------------------------------
            networking = {
                firewall.enable = false; # This host filters the container's traffic, where the container cannot change the rules
                useDHCP = false;
                useHostResolvConf = false;
                resolvconf.enable = false;
            };
            environment.etc."resolv.conf".text = lib.concatMapStrings (
                server: "nameserver ${server}\n"
            ) container.nameservers;

            # Tools ----------------------------------------------------------------------------------------------------------------------------------
            programs.nix-ld.enable = true; # Both agents download programs that expect an ordinary Linux loader
            environment.systemPackages = [
                open_link
                pkgs.curl
                pkgs.fd
                pkgs.file
                (gh_package container)
                pkgs.jq
                pkgs.nixfmt
                pkgs.nodejs
                pkgs.python3
                pkgs.ripgrep
                pkgs.unzip
                pkgs.wl-clipboard
                pkgs.xdg-utils
            ]
            ++ container.packages;

            programs.git = {
                enable = true;
                config = {
                    inherit (config.home-manager.users.beatlink.programs.git.settings) user core gpg;
                    branch.autoSetupMerge = false; # Each project's .git/config is read-only, so a new branch cannot record its upstream
                    url."https://github.com/".insteadOf = [
                        "git@github.com:"
                        "ssh://git@github.com/"
                    ];
                }
                // lib.optionalAttrs (container.signingKeyFile != null) {
                    gpg = config.home-manager.users.beatlink.programs.git.settings.gpg // {
                        format = "ssh";
                    };
                    user = config.home-manager.users.beatlink.programs.git.settings.user // {
                        signingKey = "${credentials_folder}/signing_key";
                    };
                    commit.gpgSign = true;
                }
                // lib.optionalAttrs (container.githubTokenFile != null || container.githubApp.enable) {
                    credential = {
                        useHttpPath = true;
                        "https://github.com".helper = "${git_credential_helper container}";
                    };
                };
            };

            # Credentials ----------------------------------------------------------------------------------------------------------------------------
            systemd.services.agent-credentials = {
                wantedBy = [ "multi-user.target" ];
                before = [ "agent-window.service" ];
                serviceConfig = {
                    Type = "oneshot";
                    RemainAfterExit = true;
                    User = "beatlink";
                    RuntimeDirectory = baseNameOf credentials_folder;
                    RuntimeDirectoryMode = "0700";
                    RuntimeDirectoryPreserve = true;
                    ImportCredential = [
                        "signing_key"
                        "github_token"
                    ];
                    UMask = "0377";
                };
                script = ''
                    for name in signing_key github_token; do
                        if [ -e "$CREDENTIALS_DIRECTORY/$name" ]; then
                            cp "$CREDENTIALS_DIRECTORY/$name" "$RUNTIME_DIRECTORY/$name"
                        fi
                    done
                '';
            };

            # Application ----------------------------------------------------------------------------------------------------------------------------
            systemd.services.agent-window = {
                description = container.label;
                wantedBy = [ "multi-user.target" ];
                after = [ "systemd-user-sessions.service" ];
                environment = {
                    WAYLAND_DISPLAY = "${window_target}/wayland-0";
                    XDG_SESSION_TYPE = "wayland";
                    NIXOS_OZONE_WL = "1";
                    LIBGL_ALWAYS_SOFTWARE = "1";
                    BROWSER = "agent-open-link";
                }
                // container.environment;
                # Closing the application stops the container, and with it the window
                unitConfig = {
                    SuccessAction = "poweroff";
                    FailureAction = "poweroff";
                };
                serviceConfig = {
                    User = "beatlink";
                    PAMName = "login";
                    WorkingDirectory = "~";
                    ExecStart = "${pkgs.runtimeShell} -l ${pkgs.writeShellScript "agent-window" ''
                        ${container.beforeStart}
                        exec ${container.command}
                    ''}";
                };
            };
        };
in
{
    # Options ########################################################################################################################################

    options.technet.apps.programming.agentContainers = lib.mkOption {
        default = { };
        description = "Coding agents that run in a container of their own, by container name.";
        type = lib.types.attrsOf (
            lib.types.submodule (
                { name, ... }:
                {
                    options = {
                        enable = lib.mkEnableOption "this container";

                        removeFromHost = lib.mkEnableOption "taking the same agent off the host, once its container is known to work";

                        label = lib.mkOption {
                            type = lib.types.str;
                            description = "The agent's name in the desktop's menu.";
                        };

                        icon = lib.mkOption {
                            type = lib.types.str;
                            default = "utilities-terminal";
                            description = "Icon of the menu entry that starts the container.";
                        };

                        command = lib.mkOption {
                            type = lib.types.str;
                            description = "Shell command of the application in the window. The container stops when it ends.";
                        };

                        beforeStart = lib.mkOption {
                            type = lib.types.lines;
                            default = "";
                            description = "Shell commands that run as the user, inside, before the application.";
                        };

                        environment = lib.mkOption {
                            type = lib.types.attrsOf lib.types.str;
                            default = { };
                            description = "Environment variables of the application.";
                        };

                        packages = lib.mkOption {
                            type = lib.types.listOf lib.types.package;
                            default = [ ];
                            description = "Programs added to the container.";
                        };

                        system = lib.mkOption {
                            type = lib.types.deferredModule;
                            default = { };
                            description = "Further NixOS settings of the container.";
                        };

                        persistenceRoot = lib.mkOption {
                            type = lib.types.str;
                            description = "Folder on this host that keeps the container's home, under the home's own path.";
                        };

                        projects = lib.mkOption {
                            type = lib.types.listOf (lib.types.strMatching "/[^:\\\\]+");
                            default = lib.importJSON ./projects.json;
                            defaultText = lib.literalMD "the folders in `projects.json`";
                            description = "Folders the container may write to, at the same paths. One that does not exist is skipped.";
                        };

                        privateProjectsFile = lib.mkOption {
                            type = lib.types.strMatching "/.+";
                            default = "/Storage/Files/13-Tech/TechNet/agent-containers/${name}.folders";
                            defaultText = lib.literalMD "`/Storage/Files/13-Tech/TechNet/agent-containers/<name>.folders`";
                            description = "File on this host that lists further projects, one path per line, whose names stay out of this repository. It may be missing.";
                        };

                        hiddenNames = lib.mkOption {
                            type = lib.types.listOf lib.types.str;
                            default = [
                                ".env"
                                "password.hash"
                                "dev-data"
                            ];
                            description = "Names, as shell patterns, of files and folders that show up empty, as found when the container starts.";
                        };

                        readOnlyInHome = lib.mkOption {
                            type = lib.types.listOf (
                                lib.types.submodule {
                                    options = {
                                        source = lib.mkOption {
                                            type = lib.types.str;
                                            description = "File or folder on this host.";
                                        };
                                        target = lib.mkOption {
                                            type = lib.types.strMatching "[^/:\\\\][^:\\\\]*";
                                            description = "Its place in the container's home.";
                                        };
                                    };
                                }
                            );
                            default = [ ];
                            description = "Files and folders of this host that the container may read in its home.";
                        };

                        signingKeyFile = lib.mkOption {
                            type = lib.types.nullOr lib.types.str;
                            default = null;
                            description = "Path on this host of an SSH key for the container alone, which signs its commits.";
                        };

                        githubTokenFile = lib.mkOption {
                            type = lib.types.nullOr lib.types.str;
                            default = null;
                            description = "Path on this host of a GitHub token for the container alone, used by git over HTTPS and by gh.";
                        };

                        githubApp = {
                            enable = lib.mkEnableOption "minting short-lived GitHub App installation tokens on the host for this container";
                            appId = lib.mkOption {
                                type = lib.types.ints.positive;
                                default = 1;
                                description = "ID of the GitHub App.";
                            };
                            privateKeyFile = lib.mkOption {
                                type = lib.types.str;
                                default = "";
                                description = "Path on this host of the GitHub App PEM private key (kept on the host; never enters the container).";
                            };
                            defaultOwner = lib.mkOption {
                                type = lib.types.str;
                                default = "";
                                description = "Fallback owner key from installations when a repository owner cannot be determined.";
                            };
                            installations = lib.mkOption {
                                type = lib.types.attrsOf lib.types.ints.positive;
                                default = { };
                                description = "Map of GitHub owner/org name to GitHub App installation ID.";
                            };
                            privateInstallationsFile = lib.mkOption {
                                type = lib.types.strMatching "/.+";
                                default = "/Storage/Files/13-Tech/TechNet/agent-containers/${name}.installations";
                                defaultText = lib.literalMD "`/Storage/Files/13-Tech/TechNet/agent-containers/<name>.installations`";
                                description = "File on this host that lists further installations, one `owner number` per line, which stay out of this repository. It may be missing.";
                            };
                        };

                        memoryHigh = lib.mkOption {
                            type = lib.types.str;
                            description = "Memory use above which the container is slowed down.";
                        };

                        memoryMax = lib.mkOption {
                            type = lib.types.str;
                            description = "Memory use the container cannot pass.";
                        };

                        address = lib.mkOption {
                            type = lib.types.str;
                            description = "The container's address on its private link.";
                        };

                        hostAddress = lib.mkOption {
                            type = lib.types.str;
                            description = "This host's address on the private link, a gateway with every service closed to the container.";
                        };

                        nameservers = lib.mkOption {
                            type = lib.types.listOf lib.types.str;
                            default = [
                                "1.1.1.1"
                                "9.9.9.9"
                            ];
                            description = "Public DNS servers.";
                        };

                        userRangeStart = lib.mkOption {
                            type = lib.types.ints.between 524288 1878982656;
                            default = 65536 * (15000 + lib.lists.findFirstIndex (other: other == name) 0 (lib.attrNames all));
                            defaultText = lib.literalMD "a range of its own for each container";
                            description = "First host user ID of the container's 65536, a multiple of 65536.";
                        };
                    };
                }
            )
        );
    };

    # Host ###########################################################################################################################################

    config = lib.mkIf (containers != { }) {
        assertions = [
            {
                assertion = config.networking.firewall.enable && !config.networking.nftables.enable;
                message = "technet.apps.programming.agentContainers writes its rules for the iptables firewall, which is off.";
            }
        ]
        ++ lib.concatLists (
            lib.mapAttrsToList (name: container: [
                {
                    assertion = lib.stringLength name <= 11;
                    message = "Container ${name}: a network interface name has room for 11 characters of it.";
                }
                {
                    assertion = lib.mod container.userRangeStart 65536 == 0;
                    message = "Container ${name}: userRangeStart is not a multiple of 65536.";
                }
                {
                    assertion =
                        !lib.any (folder: lib.hasPrefix "${folder}/" container.privateProjectsFile) (
                            lib.concatMap (other: [ other.persistenceRoot ] ++ other.projects) (lib.attrValues containers)
                        );
                    message = "Container ${name}: privateProjectsFile is in a folder that a container may write to.";
                }
                {
                    assertion =
                        !lib.any (folder: lib.hasPrefix "${folder}/" container.githubApp.privateInstallationsFile) (
                            lib.concatMap (other: [ other.persistenceRoot ] ++ other.projects) (lib.attrValues containers)
                        );
                    message = "Container ${name}: githubApp.privateInstallationsFile is in a folder that a container may write to.";
                }
            ]) containers
        );

        containers = lib.mapAttrs (_: container: {
            autoStart = false;
            timeoutStartSec = "5min"; # Looking for names to hide in every project takes longest just after a boot
            privateUsers = "pick";
            privateNetwork = true;
            inherit (container) hostAddress;
            localAddress = container.address;
            config = {
                imports = [
                    (inside container)
                    container.system
                ];
            };
        }) containers;

        systemd.services =
            lib.mapAttrs' (
                name: container: lib.nameValuePair "container@${name}" (container_unit name container)
            ) containers
            // lib.mapAttrs' (
                name: container:
                lib.nameValuePair "agent-github-tokens-${name}" (github_token_service name container)
            ) (lib.filterAttrs (_: c: c.githubApp.enable) containers)
            // {
                # A unit of its own, since the host's firewall is only reloaded when this module goes, which would leave the rules behind
                agent-containers-firewall = {
                    description = "Firewall rules of the agent containers";
                    wantedBy = [ "multi-user.target" ];
                    after = [
                        "firewall.service"
                        "systemd-sysctl.service"
                    ];
                    path = [
                        pkgs.iptables
                        pkgs.procps
                    ];
                    serviceConfig = {
                        Type = "oneshot";
                        RemainAfterExit = true;
                    };
                    script = firewall_commands;
                    preStop = ip46tables + firewall_stop_commands;
                };
            };

        systemd.timers = lib.mapAttrs' (
            name: _:
            lib.nameValuePair "agent-github-tokens-${name}" {
                description = "Renew GitHub App installation tokens for the ${name} container";
                wantedBy = [ "timers.target" ];
                timerConfig = {
                    OnBootSec = "1m";
                    OnUnitActiveSec = "30m";
                };
            }
        ) (lib.filterAttrs (_: c: c.githubApp.enable) containers);

        environment.systemPackages = [
            agent_container
        ]
        ++ lib.concatLists (lib.mapAttrsToList menu_entries containers);

        # agent-window-<name>.service runs under systemd --user (no logind seat), so subject.local and subject.active are false.
        # systemctl start --wait also calls RefUnit (verb is not start/stop), so authorize the two container units without filtering verb.
        security.polkit.extraConfig = ''
            polkit.addRule(function(action, subject) {
                if (action.id == "org.freedesktop.systemd1.manage-units" &&
                    ${
                        builtins.toJSON (map (name: "container@${name}.service") names)
                    }.indexOf(action.lookup("unit")) >= 0 &&
                    subject.user == "beatlink") {
                    return polkit.Result.YES;
                }
            });
        '';
    };
}
