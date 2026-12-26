# Frigate ############################################################################################################################################
#
# Local NVR with OpenVINO GPU object detection, MQTT arming/disarming, and Syncthing-backed recordings.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.services.frigate;
in
{
    options.technet.services.frigate = {
        enable = lib.mkEnableOption "Frigate NVR";

        domain = lib.mkOption {
            type = lib.types.str;
            default = "frigate.${lib.toLower config.networking.hostName}.technet";
            description = "HTTPS hostname for nginx.";
        };

        port = lib.mkOption {
            type = lib.types.port;
            default = 9310;
            description = "Loopback HTTP port for Frigate's internal nginx listener.";
        };

        usbReplugId = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "USB sysfs device ID (e.g. \"1-1\") to unbind and rebind before Frigate starts to clear wedged webcams.";
        };
    };

    config = lib.mkIf cfg.enable {
        # keras 3.16 pulls grain into Frigate, and grain's logging summary test fails in the build sandbox; drop once nixpkgs skips it
        nixpkgs.overlays = [
            (_: prev: {
                pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
                    (_: pyprev: {
                        grain = pyprev.grain.overridePythonAttrs (old: {
                            disabledTests = (old.disabledTests or [ ]) ++ [ "test_execution_summary_with_logging" ];
                        });
                    })
                ];
            })
        ];

        technet.filesystems.storage.dependents = [ "frigate" ];
        users.users.frigate.uid = 995;
        users.groups.frigate.gid = 995;

        sops.secrets."frigate_env" = {
            sopsFile = "${config.technet.security.sops.path}/frigate.yaml";
            owner = "frigate";
            group = "frigate";
            restartUnits = [ "frigate.service" ];
        };

        systemd.tmpfiles.settings."Frigate" = {
            "/Storage/Services/Frigate" = {
                d = {
                    user = "frigate";
                    group = "frigate";
                    mode = "0750";
                };
                # Group-writable, not 0750: this recurses through the recordings bind mount, so a stricter mode here locks Syncthing out of the folder root.
                Z = {
                    user = "frigate";
                    group = "frigate";
                    mode = "0770";
                };
            };
        };

        # The recordings live one level inside the Syncthing folder under /Storage/Files, so the folder marker at its root sits outside
        # Frigate's pruning of empty directories, and are mounted where Frigate expects to write them.
        fileSystems."/var/lib/frigate/recordings" = {
            device = "/Storage/Files/04-Home/Frigate/Recordings";
            fsType = "none";
            options = [
                "bind"
                "nofail"
            ];
            depends = [
                "/Storage"
                "/var/lib/frigate"
            ];
        };

        # The recordings tree is 0770 frigate:frigate, so it is unreadable without this.
        users.users.beatlink.extraGroups = [ "frigate" ];

        # tmpfiles refuses the beatlink-to-frigate ownership change below /Storage/Files, so the bind source is made here instead.
        systemd.services.frigate-recordings-dir = {
            description = "Create the Frigate recordings bind source";
            wantedBy = [ "var-lib-frigate-recordings.mount" ];
            before = [ "var-lib-frigate-recordings.mount" ];
            unitConfig = {
                DefaultDependencies = false; # Default ordering after sysinit.target would put this behind the local mounts it has to precede
                RequiresMountsFor = [ "/Storage/Files/04-Home/Frigate" ];
            };
            serviceConfig.Type = "oneshot";
            script = ''
                ${pkgs.coreutils}/bin/install -d -m 0770 -o frigate -g frigate /Storage/Files/04-Home/Frigate/Recordings
            '';
        };

        services = {
            udev.extraRules = ''
                ACTION=="add", SUBSYSTEM=="video4linux", KERNELS=="video0", RUN+="${pkgs.v4l-utils}/bin/v4l2-ctl -d /dev/video0 --set-fmt-video=width=1280,height=720,pixelformat=MJPG --set-parm=30"
            '';

            frigate = {
                enable = true;
                hostname = "frigate";
                # The check parses the config for real, so it needs the two things the sandbox lacks: the labelmap off /Storage and the interpolated MQTT secret.
                preCheckConfig = ''
                    substituteInPlace $out \
                        --replace-fail "/Storage/Services/Frigate/coco_91cl_bkgr.txt" "${config.services.frigate.package}/share/frigate/labelmap.txt"
                    export FRIGATE_MQTT_PASSWORD=placeholder

                    # A rejected config drops Frigate into safe mode and still exits 0, so the module's own check needs this to become a real build failure.
                    if ${config.services.frigate.package.python.interpreter} -m frigate --validate-config 2>&1 | tee /dev/stderr | grep -q "Config Validation Errors"; then
                        exit 1
                    fi
                '';
                settings = {
                    # Frigate migrates any config older than this on start, and the store path is read-only, so a stale value here means it runs un-migrated.
                    version = "0.18-0";
                    database.path = "/Storage/Services/Frigate/data/frigate.db";
                    mqtt = {
                        enabled = true;
                        host = "127.0.0.1";
                        user = "frigate";
                        password = "{FRIGATE_MQTT_PASSWORD}";
                        stats_interval = "60";
                    };
                    detectors.ov = {
                        type = "openvino";
                        device = "GPU";
                    };
                    model = {
                        width = "300";
                        height = "300";
                        input_tensor = "nhwc";
                        input_pixel_format = "bgr";
                        path = "/Storage/Services/Frigate/ssdlite_mobilenet_v2.xml";
                        labelmap_path = "/Storage/Services/Frigate/coco_91cl_bkgr.txt";
                    };
                    record = {
                        enabled = true;
                        # Both default to 0 days, which is what keeps the tree to review clips only rather than a rolling continuous buffer.
                        continuous.days = 0;
                        motion.days = 0;
                        alerts = {
                            pre_capture = 5;
                            post_capture = 10;
                            retain = {
                                days = 14;
                                mode = "active_objects";
                            };
                        };
                        detections = {
                            pre_capture = 5;
                            post_capture = 10;
                            retain = {
                                days = 14;
                                mode = "active_objects";
                            };
                        };
                    };
                    motion = {
                        threshold = 25;
                        contour_area = 100;
                        improve_contrast = true;
                    };
                    objects = {
                        track = [ "person" ];
                        filters.person.min_score = 0.6;
                    };
                    cameras.apartment = {
                        # Armed/disarmed is driven by Home Assistant over MQTT:
                        #   frigate/apartment/enabled/set  <- "ON" / "OFF"
                        # While OFF, Frigate runs no capture, detection or recording
                        # for this camera (go2rtc keeps the restream up regardless).
                        #
                        # This MUST stay true: Frigate refuses an MQTT "ON" unless the
                        # camera is enabled in the config file ("Camera must be enabled
                        # in the config to be turned on via MQTT"), so setting false
                        # here would make the camera impossible to arm. It starts armed.
                        enabled = true;
                        ffmpeg = {
                            input_args = [
                                "-f"
                                "v4l2"
                                "-input_format"
                                "mjpeg"
                                "-video_size"
                                "1280x720"
                                "-framerate"
                                "30"
                            ];
                            inputs = [
                                {
                                    path = "/dev/video0";
                                    roles = [
                                        "detect"
                                        "record"
                                    ];
                                }
                            ];
                            # No hwaccel_args: this camera delivers MJPEG, and VAAPI
                            # is for H.264/H.265 streams. Forcing preset-vaapi on
                            # MJPEG made ffmpeg fail in the hwdownload filter
                            # ("Failed to sync surface", "Failed to download frame:
                            # -5") and crash roughly every two minutes, taking
                            # recording down for the length of each restart. Frigate
                            # flagged it at startup too ("Did not detect hwaccel").
                            # MJPEG is cheap to decode in software, and detection
                            # still runs on the GPU via the openvino detector.
                        };
                        detect = {
                            enabled = true;
                            width = 1280;
                            height = 720;
                            fps = 5;
                        };
                        record.enabled = true;
                        snapshots = {
                            enabled = true;
                            timestamp = true;
                            bounding_box = true;
                            retain.default = 14;
                        };

                        # Optional — mask out areas that cause false triggers
                        # e.g. a window with moving trees or a flickering light
                        # motion.mask = [ "0,0,1280,150" ];  # Mask top strip of frame
                    };
                };
            };

            nginx.virtualHosts.frigate.listen = lib.mkIf config.technet.services.nginx.enable [
                {
                    addr = "127.0.0.1";
                    inherit (cfg) port;
                }
            ];
        };

        # Fix for frigate using ffmpeg-headless which is missing some filters
        systemd.services.frigate = {
            path = [ pkgs.ffmpeg-full ];
            serviceConfig = {
                EnvironmentFile = config.sops.secrets."frigate_env".path;
                # The database lives outside the state directory, and the unit runs ProtectSystem=strict, so it needs write access granted; 0.18 also writes a backup there before each migration.
                ReadWritePaths = [ "/Storage/Services/Frigate/data" ];
                AmbientCapabilities = "CAP_PERFMON";
                SupplementaryGroups = [
                    "video"
                    "render"
                ];
                # The webcam wedges into a state where it enumerates but only ever
                # delivers truncated frames; a physical replug is what clears it.
                # Unbind/rebind at the usb driver level re-enumerates the device
                # for the same effect. The 5s delay lets the port settle before
                # rebinding; the 2s gives uvcvideo time to reattach (and the udev
                # rule above time to re-apply the MJPG format) before ffmpeg opens
                # the device. The "+" prefix runs this as root, which writing to
                # /sys/bus/usb/drivers requires — the unit itself stays unprivileged.
                ExecStartPre = lib.mkIf (cfg.usbReplugId != null) [
                    "+${pkgs.writeShellScript "frigate-usb-replug" ''
                        usb_id=${cfg.usbReplugId}
                        if [ -e /sys/bus/usb/devices/$usb_id ]; then
                            echo -n "$usb_id" > /sys/bus/usb/drivers/usb/unbind || true
                            sleep 5
                            echo -n "$usb_id" > /sys/bus/usb/drivers/usb/bind || true
                            sleep 2
                        fi
                    ''}"
                ];
            };
        };

        environment.persistence."/Storage/Services/Frigate".directories = [ "/var/lib/frigate" ];

        technet.services.nginx.vhosts."frigate-web" = lib.mkIf config.technet.services.nginx.enable {
            inherit (cfg) domain port;
            authelia = config.technet.services.authelia.enable;
        };
    };
}
