{
    services.mosquitto = {
        enable = true;
        listeners = [
            {
                address = "127.0.0.1";
                port = 1883;
                #acl = [ "pattern readwrite #" ];
                users = {
                    homeassistant = {
                        acl = [
                            "readwrite #"
                        ];
                        hashedPassword = "$7$removed";
                    };
                    frigate = {
                        acl = [
                            "readwrite #"
                        ];
                        hashedPassword = "$7$removed";
                    };
                };
                #omitPasswordAuth = true;
                #settings.allow_anonymous = true;

            }
        ];
    };

    networking.firewall = {
        enable = true;
        allowedTCPPorts = [ 1883 ];
    };
}
