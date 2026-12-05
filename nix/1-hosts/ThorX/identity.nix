# ThorX identity: the Android phone, configured on the device; it has an identity here but no NixOS system

{
    technet.host = {
        addresses = {
            lan = "192.168.0.6";
            wireguard = "10.100.100.5";
            mac = "9c:39:28:8b:59:16";
        };
        wireguard.publicKey = "/TCFjby/XxSkAQxuWcL5Kv5ggOlYJtloyU+z1I8wGWs=";
        syncthing = {
            id = "RF7HAZM-3YMVS35-XDXVMV4-QIVBTY2-MHJTUMI-PYWVRVS-AIII5DI-JOITXA3";
            folders = [
                "ActivityWatch"
                "Documents"
                "Downloads"
                "eBooks"
                "Music"
                "Pictures"
                "Sounds"
                "Videos"
            ];
        };
    };
}
