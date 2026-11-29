{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  zstd,

  # 运行时依赖（autoPatchelf 用）+ 包装 PATH（ffmpeg / wl-clipboard）
  glib,
  gtk3,
  gdk-pixbuf,
  cairo,
  pango,
  libX11,
  libXext,
  libXfixes,
  libXi,
  libXtst,
  libxcb,
  libxkbcommon,
  wayland,
  SDL2,
  pipewire,
  libei,
  ffmpeg,
  wl-clipboard,
}:

let
  pname = "uu-remote";
  version = "0.2.70";

  # 大文件优先用 ~/Downloads 下的同名文件（需 --impure 才能读取本地路径），
  # 没有时再从 GitHub Releases 下载；两者 content hash 相同，store 路径一致。
  fileName = "uu-remote-linux_${version}_amd64.deb";
  srcHash = "14a9d0d9eaecf5ef7d4602ea4f9a3dd424223cc7ea721b8fd0cf6ee79d93c365";
  url = "https://github.com/VallierDev/uu-remote-linux/releases/download/v${version}/${fileName}";

  src =
    let
      # getEnv 只在 --impure 求值下生效；纯求值下读不到 HOME，回退 fetchurl。
      localFile = /. + "${builtins.getEnv "HOME"}/Downloads/${fileName}";
      local = builtins.tryEval (
        builtins.path {
          path = localFile;
          name = fileName;
          recursive = false;
          sha256 = srcHash;
        }
      );
    in
    if local.success then
      local.value
    else
      fetchurl {
        inherit url fileName;
        sha256 = srcHash;
      };
in
stdenv.mkDerivation {
  inherit pname version src;

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
    zstd
  ];

  buildInputs = [
    glib
    gtk3
    gdk-pixbuf
    cairo
    pango
    libX11
    libXext
    libXfixes
    libXi
    libXtst
    libxcb
    libxkbcommon
    wayland
    SDL2
    pipewire
    libei
  ];

  dontBuild = true;
  dontStrip = true;
  # deb 里的 data.tar.zst 由上游打包；手动解包避免 dpkg-deb 的兼容性问题。
  unpackPhase = ''
    runHook preUnpack
    mkdir extracted
    (
      cd extracted
      ar x $src
      tar --use-compress-program=unzstd -xf data.tar.zst --no-same-permissions
    )
    sourceRoot=extracted
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    # 布局与 deb 保持一致：bin 下的二进制通过 ../lib/uu-remote-linux
    # 相对路径查找捕获插件（libuu-portal.so / libuu-wayland.so）。
    mkdir -p $out/bin $out/lib/uu-remote-linux
    cp usr/bin/uuremote-server usr/bin/uuremote-viewer $out/bin/
    cp usr/lib/uu-remote-linux/*.so $out/lib/uu-remote-linux/

    wrapProgram $out/bin/uuremote-server \
      --prefix PATH : "${lib.makeBinPath [ ffmpeg wl-clipboard ]}"
    wrapProgram $out/bin/uuremote-viewer \
      --prefix PATH : "${lib.makeBinPath [ ffmpeg ]}"

    # 桌面入口与图标（deb 自带 hicolor scalable SVG）
    mkdir -p $out/share/applications $out/share/icons
    cp usr/share/applications/*.desktop $out/share/applications/
    cp -r usr/share/icons/hicolor $out/share/icons/

    # systemd 用户单元：deb 写死 /usr/bin，这里指向包内路径。
    # 安装到 share/systemd/user，systemd 会通过 XDG_DATA_DIRS（含 ~/.nix-profile/share）发现。
    mkdir -p $out/share/systemd/user
    substitute usr/lib/systemd/user/uuremote-native.service \
      $out/share/systemd/user/uuremote-native.service \
      --replace-fail "ExecStart=/usr/bin/uuremote-server" "ExecStart=$out/bin/uuremote-server"

    # uinput 权限规则：profile 级安装不会生效，需要系统级 udev 配置时
    # 手动把该文件加入 NixOS services.udev.extraRules。
    mkdir -p $out/share/doc/uu-remote
    cp usr/share/doc/uu-remote-linux/60-uu-remote-linux-uinput.rules \
      $out/share/doc/uu-remote/

    runHook postInstall
  '';

  meta = {
    description = "Unofficial native Linux host for NetEase UU Remote";
    homepage = "https://github.com/VallierDev/uu-remote-linux";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
    mainProgram = "uuremote-server";
  };
}
