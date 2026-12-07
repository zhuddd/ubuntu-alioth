#!/bin/bash
# 统一登录界面与锁屏的外观（壁纸 + 主题明暗 + 屏幕键盘）
#
#   sudo bash scripts/unify-login-style.sh [壁纸路径]
#   （默认 /usr/share/backgrounds/gnome/adwaita-d.jpg）
#
# 背景知识（实测得出）：
#   - GDM 登录界面背景由 Ubuntu 补丁 com.ubuntu.login-screen 控制
#     （screenShield.js _refreshBackground() -> #lockDialogGroup 内联样式），
#     为空时回退 CSS 纯色 #282828；
#   - 锁屏/桌面背景走 org.gnome.desktop.background，按 color-scheme 选
#     picture-uri / picture-uri-dark —— 两个用户 color-scheme 不一致就会
#     各显示一张图（浅/深两个变体）；
#   - 控件明暗（对话框、时钟等）由 org.gnome.desktop.interface color-scheme
#     决定，登录界面(gdm)与锁屏(k40)必须一致。
# 所以：所有壁纸键指到同一张图 + 两个用户 color-scheme 对齐。
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "请用 sudo 运行"; exit 1; }
WP="${1:-/usr/share/backgrounds/gnome/adwaita-d.jpg}"
[[ -f "$WP" ]] || { echo "壁纸不存在: $WP"; exit 1; }
URI="file://$WP"
echo "[style] 统一外观: $WP"

G() { local u="$1"; shift; sudo -u "$u" dbus-run-session gsettings "$@"; }
GGDM() { sudo -u gdm env DCONF_PROFILE=gdm dbus-run-session gsettings "$@"; }

for u in k40 gdm; do
  echo "[style] --- $u ---"
  G "$u" set org.gnome.desktop.background  picture-uri           "$URI"
  G "$u" set org.gnome.desktop.background  picture-uri-dark      "$URI"
  G "$u" set org.gnome.desktop.screensaver picture-uri           "$URI"
  G "$u" set com.ubuntu.login-screen       background-picture-uri "$URI"
  G "$u" set com.ubuntu.login-screen       background-size       cover
  G "$u" set com.ubuntu.login-screen       background-repeat     no-repeat
  G "$u" set org.gnome.desktop.a11y.applications screen-keyboard-enabled true
done
# gdm 的色板用 DCONF_PROFILE 读写（greeter 环境带此变量）
GGDM set org.gnome.desktop.interface color-scheme prefer-dark
G k40   set org.gnome.desktop.interface color-scheme prefer-dark

echo "[style] 更新系统级 dconf（gdm.d/01-style）"
mkdir -p /etc/dconf/db/gdm.d
tee /etc/dconf/db/gdm.d/01-style > /dev/null <<EOF
[org/gnome/desktop/background]
picture-uri='$URI'
picture-uri-dark='$URI'
color-shading-type='solid'

[org/gnome/desktop/screensaver]
picture-uri='$URI'

[com/ubuntu/login-screen]
background-picture-uri='$URI'
background-size='cover'
background-repeat='no-repeat'

[org/gnome/desktop/interface]
color-scheme='prefer-dark'
gtk-theme='Adwaita'
icon-theme='Adwaita'
cursor-theme='Adwaita'
font-name='Cantarell 11'

[org/gnome/desktop/a11y/applications]
screen-keyboard-enabled=true
EOF
dconf update

echo "[style] 断言验证"
fail=0
for u in k40 gdm; do
  for kv in "org.gnome.desktop.background picture-uri" \
            "org.gnome.desktop.background picture-uri-dark" \
            "org.gnome.desktop.screensaver picture-uri" \
            "com.ubuntu.login-screen background-picture-uri"; do
    got=$(G "$u" get $kv | tr -d "'")
    [[ "$got" == "$URI" ]] || { echo "FAIL $u $kv = $got"; fail=1; }
  done
done
[[ "$(GGDM get org.gnome.desktop.interface color-scheme)" == "'prefer-dark'" ]] || { echo "FAIL gdm color-scheme"; fail=1; }
[[ "$(G k40 get org.gnome.desktop.interface color-scheme)" == "'prefer-dark'" ]] || { echo "FAIL k40 color-scheme"; fail=1; }
[[ $fail == 0 ]] && echo ALL_ASSERTS_PASS || { echo ASSERT_FAILED; exit 1; }

echo "[style] 重启 GDM 生效（图形会话注销，SSH 不受影响）"
systemctl restart gdm
echo "[style] 完成 — 登录界面与锁屏现在壁纸/主题/屏幕键盘一致"
