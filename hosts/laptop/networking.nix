{...}: {
  networking.hostName = "lenny-laptop";
  networking.networkmanager.enable = true;

  # Nothing on this host needs the network up before login, and waiting on the
  # WPA-Enterprise handshake cost ~57s of every boot. NetworkManager still
  # connects normally in the background.
  systemd.services.NetworkManager-wait-online.enable = false;

  # The MT7922 (mt7921e) misses EAPOL frames in power save: on IONIS every
  # roam stalled at "EAP authentication started" until NM timed out.
  networking.networkmanager.wifi.powersave = false;
  # Stays on wpa_supplicant: iwd failed PEAP on IONIS after roams ("EAP
  # negotiation stopped after the Identity exchange", 4-way handshake reason 15).

  # Without resolved, tailscaled overwrites resolv.conf with 100.100.100.100 and
  # forwards everything to the resolvers it saw at `up`, which go stale (slow
  # timeouts) after a network change. With resolved it only claims ts.abe.lc.
  services.resolved.enable = true;

  services.openssh.enable = false;

  services.tailscale = {
    enable = true;
    # Opens UDP 41641 so peers can connect directly instead of via DERP.
    openFirewall = false;
    extraSetFlags = [
      # Lets lenny run `tailscale up/down` without sudo.
      "--operator=lenny"
      # wg-home already routes 192.168.1.0/24; accepting tailnet subnet routes
      # would let tailscale0 capture it (table 52 is looked up before main).
      "--accept-routes=false"
    ];
  };

  nix.settings = {
    substituters = ["https://s3.cri.epita.fr/cri-nix-cache.s3.cri.epita.fr"];
    trusted-public-keys = ["cache.nix.cri.epita.fr:qDIfJpZWGBWaGXKO3wZL1zmC+DikhMwFRO4RVE6VVeo="];
  };
}
