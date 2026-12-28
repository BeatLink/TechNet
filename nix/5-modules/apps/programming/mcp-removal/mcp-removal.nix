# MCP Removal ########################################################################################################################################
#
# Keeps coding agents free of MCP servers: takes every server, with the tokens it carries, out of the files they keep them in, at boot and when
# this unit changes. An app that is open keeps its connections until it is restarted, and may write its list back.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.programming.mcpRemoval;
in
{
    options.technet.apps.programming.mcpRemoval.files = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "JSON files whose mcpServers lists are emptied, each project's own lists included.";
    };

    config = lib.mkIf (cfg.files != [ ]) {
        systemd.services.mcp-removal = {
            description = "Take MCP servers out of the coding agents' files";
            wantedBy = [ "multi-user.target" ];
            unitConfig.RequiresMountsFor = map dirOf cfg.files;
            serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
                User = "beatlink";
                UMask = "0077";
                ExecStart = "${pkgs.python3}/bin/python3 -I ${./remove_mcp_servers.py} ${lib.escapeShellArgs cfg.files}";
            };
        };
    };
}
