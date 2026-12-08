# X-Monitor Alerts ###################################################################################################################################
#
# Home Assistant package that forwards X-Monitor notifications from a loopback-only webhook to the phone companion app.
#

{
    config,
    lib,
    ...
}:
let
    cfg = config.technet.services.homeAssistant;
    webhookId = "vigil-alerts-nhl7efetwt6wbo139wfs"; # Kept from Vigil; the id is only a secret path, so renaming it gains nothing
    phone = "notify.mobile_app_thor";
    json = field: "{{ trigger.json.${field} }}";
in
{
    config = lib.mkIf cfg.enable {
        services.home-assistant.config.homeassistant.packages.x_monitor_alerts = {
            # Automations ----------------------------------------------------------------------------------------------------------------------------
            automation = [
                {
                    id = "vigil_alert_to_phone"; # Kept from Vigil, so Home Assistant keeps this automation's entity and history
                    alias = "X-Monitor Alert To Phone";
                    mode = "queued";
                    triggers = [
                        {
                            trigger = "webhook";
                            webhook_id = webhookId;
                            local_only = true;
                            allowed_methods = [ "POST" ];
                        }
                    ];
                    actions = [
                        {
                            choose = [
                                {
                                    conditions = [
                                        {
                                            condition = "template";
                                            value_template = "{{ trigger.json.kind == 'recovered' and trigger.json.monitor.id }}";
                                        }
                                    ];
                                    sequence = [
                                        {
                                            action = phone;
                                            data = {
                                                message = "clear_notification";
                                                data.tag = json "monitor.id";
                                            };
                                        }
                                    ];
                                }
                            ];
                            default = [
                                {
                                    action = phone;
                                    data = {
                                        title = json "title";
                                        message = json "body";
                                        data = {
                                            tag = "{{ trigger.json.monitor.id or 'vigil-group' }}";
                                            clickAction = json "url";
                                            priority = "{{ 'high' if trigger.json.status == 'failed' else 'normal' }}";
                                            ttl = 0;
                                        };
                                    };
                                }
                            ];
                        }
                    ];
                }
            ];
        };
    };
}
