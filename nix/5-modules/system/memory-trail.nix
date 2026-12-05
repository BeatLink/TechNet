# Memory Trail #######################################################################################################################################
#
# Logs memory, swap and memory pressure to the journal every 5 seconds, so whatever drove a host into a freeze is on record after the reboot.
#

{
    config,
    lib,
    pkgs,
    ...
}:
{
    options.technet.system.memoryTrail.enable =
        lib.mkEnableOption "logging memory and swap use to the journal every 5 seconds";

    config = lib.mkIf config.technet.system.memoryTrail.enable {
        systemd.services.memory-trail = {
            description = "Log memory and swap use to the journal";
            wantedBy = [ "multi-user.target" ];
            path = [ pkgs.gawk ];
            serviceConfig = {
                Restart = "always";
                SyslogLevel = "debug"; # Below journald's console level, so the lines stay off the console and serial login screens
            };
            script = ''
                swap_pages() { awk '$1 == "pswpin" { i = $2 } $1 == "pswpout" { o = $2 } END { print i, o }' /proc/vmstat; }
                read -r last_in last_out < <(swap_pages)
                while sleep 5; do
                    read -r now_in now_out < <(swap_pages)
                    memory=$(awk '{ kb[$1] = $2 } END {
                        printf "available %dM, swap used %dM", kb["MemAvailable:"] / 1024, (kb["SwapTotal:"] - kb["SwapFree:"]) / 1024
                    }' /proc/meminfo)
                    swapped="pages swapped in $((now_in - last_in)) out $((now_out - last_out))"
                    pressure=$(awk '{ split($2, avg, "="); printf " %s %s", $1, avg[2] }' /proc/pressure/memory)
                    echo "$memory, $swapped, pressure$pressure"
                    last_in=$now_in
                    last_out=$now_out
                done
            '';
        };
    };
}
