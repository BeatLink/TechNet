# Thor identity: what other hosts know about it

{
    technet.host = {
        addresses = {
            lan = "192.168.0.5";
            wireguard = "10.100.100.4";
            mac = "02:ba:38:78:9f:56";
        };
        wireguard = {
            publicKey = "3HLX2V7Z1+40bXbetzOt/K8BX7/65my77j0SlwIBDXo=";
            keepalive = false; # A packet queued for a sleeping phone sets off a handshake retry every 5s, and the phone keeps its own NAT path open
        };
        ssh = {
            hostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMy7r0+HLy2pOSH8Je8IEUty7j2qHHbcpHWMo1Xdg0mU";
            # The initrd has no WireGuard, so it answers only on the LAN address, and Thor gets no WireGuard-based aliases
            initrdHostKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIP0HPTCMyqXEvmT4MxXqMVLqhEY016PYyMo/mnd4fZu8";
        };
        waypipe.publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKVJQ2vYs4+U7rJz4COohgtzTa5k/wXNOtJpX7k6YUjg waypipe-thor-to-heimdall";
    };
}
