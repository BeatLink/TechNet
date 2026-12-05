# Ragnarok identity: what other hosts know about it

{
    technet.host = {
        addresses = {
            lan = "192.168.0.7";
            wireguard = "10.100.100.6";
            mac = "a8:1e:84:32:4d:ca";
        };
        wireguard.publicKey = "rntfoR0iPjL90MhrwIFOVI0hSoZ8hHj8A512Q4+1hk4=";
        dns.subdomains = [
            "ir-blaster"
            "ir-learn"
            "syncthing"
        ];
        ssh = {
            hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIInjkzjQG+KUcN1roAomyDKJiJLaHbiKBd46GjSBTbi1";
            initrdHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINtSfkBwSLxZxsjO/cvDpeY6j3DA95qOMsapWBAjv2hu";
            aliases = true;
        };
        syncthing = {
            id = "FSC6NQO-AS3VEAV-7TDTECF-MHBLG4P-A2SGTKM-E4ZTEBH-5TLLFR2-DMWGNQK";
            folders = [
                "ActivityWatch"
                "Documents"
                "Downloads"
                "eBooks"
                "Music"
                "Pictures"
                "Sounds"
                "Torrents"
                "Videos"
            ];
        };
        # Ragnarok holds the remote repositories, which its agent can read locally
        xBackups.agentKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIWwX835zk3CXBjSgi62Y8covbX0PexYRuGISUy3p23/ x-backups-agent-ragnarok";
    };
}
