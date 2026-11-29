{ config, pkgs, lib, self, username, ... }:

{
  programs.firefox.enable = true;
  environment.systemPackages = with pkgs; [
    wl-clipboard xclip
    dconf2nix
    desktop-file-utils libnotify brightnessctl 
    google-chrome vscodium
    android-tools
    localsend
    self.packages.${pkgs.stdenv.hostPlatform.system}.trae-cn
  ];

  # localsend端口放行
  networking.firewall.allowedTCPPorts = [ 53317 ];
  networking.firewall.allowedUDPPorts = [ 53317 ];

  # 远控工具（uu-remote 等）注入键鼠需要 /dev/uinput 权限
  hardware.uinput.enable = true;
  users.users.${username}.extraGroups = [ "uinput" ];
}
