# Antigravity's Container ############################################################################################################################
#
# Antigravity IDE with an empty home of its own.
#

{
    config,
    lib,
    pkgs,
    ...
}:
let
    cfg = config.technet.apps.programming.agentContainers.antigravity;
in
{
    config = lib.mkMerge [
        {
            technet.apps.programming.agentContainers.antigravity = {
                label = "Antigravity";
                icon = "antigravity-ide";
                persistenceRoot = "/Storage/Apps/Programming/AntigravityContainer";
                address = "10.233.2.2";
                hostAddress = "10.233.2.1";
                memoryHigh = "4G";
                memoryMax = "5G";

                packages = [ pkgs.antigravity-ide ];
                beforeStart = "${pkgs.python3}/bin/python3 -I ${../mcp-removal/remove_mcp_servers.py} ~/.gemini/config/mcp_config.json || true";
                command = "antigravity-ide --wait --password-store=basic";
            };
        }

        (lib.mkIf (cfg.enable && cfg.removeFromHost) {
            technet.apps.programming.antigravity.enable = lib.mkForce false;
        })
    ];
}
