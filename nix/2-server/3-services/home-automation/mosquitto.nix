{
    services.mosquitto = {
        enable = true;
        listeners = [
            {
                address = "127.0.0.1";
                port = 1883;
                users = {
                    homeassistant = {
                        acl = [ "readwrite frigate" ];
                        hashedPassword = "$7$removed";
                    };
                    frigate = {
                        acl = [ "readwrite frigate" ];
                        hashedPassword = "$7$removed";
                    };
                };
            }
        ];
    };
}
