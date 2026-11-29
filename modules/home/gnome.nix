{ config, pkgs, ... }:

let
  # 新装应用的桌面入口/图标要出现在应用菜单，依赖 GIO 的 GAppInfoMonitor。
  # 它用 inotify 监视的是 $XDG_DATA_DIRS 下 applications 目录“经符号链接解析后”的
  # 真实路径（/nix/store/...）；nix profile 切换只替换符号链接，旧 store 目录内容
  # 不变，收不到变化事件，于是以前必须重新登录才会刷新菜单。
  # 下面在始终被监视的真实目录 ~/.local/share/applications 里临时增删一个隐藏条目，
  # 触发 GAppInfoMonitor 重新扫描全部 XDG_DATA_DIRS。
  refreshDesktop = pkgs.writeShellScript "xdg-desktop-refresh" ''
    set -eu
    apps_dir="''${XDG_DATA_HOME:-$HOME/.local/share}/applications"
    ${pkgs.coreutils}/bin/mkdir -p "$apps_dir"
    probe="$apps_dir/.desktop-refresh-$$.desktop"
    ${pkgs.coreutils}/bin/printf '%s\n' '[Desktop Entry]' 'Type=Application' 'Name=desktop-refresh' 'NoDisplay=true' 'Exec=${pkgs.coreutils}/bin/true' > "$probe"
    ${pkgs.coreutils}/bin/sleep 0.5
    ${pkgs.coreutils}/bin/rm -f "$probe"
  '';

  # nixos-rebuild 先切换 /nix/var/nix/profiles/system，激活脚本末尾才更新
  # /run/current-system；等两者一致（即切换完成）再刷新，避免扫到旧闭包。
  refreshAfterSystemSwitch = pkgs.writeShellScript "xdg-desktop-refresh-system" ''
    set -u
    system_profile=/nix/var/nix/profiles/system
    i=0
    while [ -L "$system_profile" ] && [ "$(${pkgs.coreutils}/bin/readlink -f /run/current-system)" != "$(${pkgs.coreutils}/bin/readlink -f "$system_profile")" ]; do
      i=$((i + 1))
      [ "$i" -ge 240 ] && break
      ${pkgs.coreutils}/bin/sleep 0.5
    done
    exec ${refreshDesktop}
  '';
in
{
  # 注意：不要用 programs.gnome-shell.extensions。
  # 只要它非空，home-manager 每次 switch 都会用一份固定列表覆盖
  # org/gnome/shell.enabled-extensions，手动启用的扩展会被一并关闭
  # （appindicator 等未列入该列表的扩展同样会被关）。
  # 这里只负责把扩展包装进来，启用状态交给 GNOME 自己维护。
  home.packages = with pkgs.gnomeExtensions; [
    net-speed-simplified
    just-perfection
    gsconnect
  ];

  # 与系统级 modules/gui/gnome.nix 保持一致，确保用户扩展不会被整体禁用。
  dconf.settings."org/gnome/shell".disable-user-extensions = false;

  dconf.enable = true;

  # ── 安装应用后自动刷新桌面菜单（系统层面，与具体安装脚本无关）──
  # 用户 profile 变化：nix profile install / nix-env -i 等
  systemd.user.services.xdg-desktop-refresh = {
    Unit.Description = "刷新桌面应用菜单（用户 profile 变化）";
    Service = {
      Type = "oneshot";
      ExecStart = "${refreshDesktop}";
    };
  };
  systemd.user.paths.xdg-desktop-refresh = {
    Unit.Description = "监听用户 Nix profile 变化";
    Path = {
      PathChanged = "${config.home.homeDirectory}/.local/state/nix/profiles";
      Unit = "xdg-desktop-refresh.service";
    };
    Install.WantedBy = [ "default.target" ];
  };

  # 系统 profile 变化：nixos-rebuild switch
  systemd.user.services.xdg-desktop-refresh-system = {
    Unit.Description = "刷新桌面应用菜单（系统 profile 变化）";
    Service = {
      Type = "oneshot";
      ExecStart = "${refreshAfterSystemSwitch}";
    };
  };
  systemd.user.paths.xdg-desktop-refresh-system = {
    Unit.Description = "监听系统 Nix profile 变化";
    Path = {
      PathChanged = "/nix/var/nix/profiles";
      Unit = "xdg-desktop-refresh-system.service";
    };
    Install.WantedBy = [ "default.target" ];
  };

  # 导出 GNOME 键盘设置
  # dconf dump / | dconf2nix > gnome-keys.nix
  # dconf dump /org/gnome/settings-daemon/plugins/media-keys/ | nix run nixpkgs#dconf2nix
}
