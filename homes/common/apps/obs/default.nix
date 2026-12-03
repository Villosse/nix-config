{pkgs, ...}: {
  programs.obs-studio = {
    enable = true;
    # DistroAV = NDI in/out; ndi-6 (the runtime) comes with it.
    plugins = [pkgs.obs-studio-plugins.distroav];
  };
}
