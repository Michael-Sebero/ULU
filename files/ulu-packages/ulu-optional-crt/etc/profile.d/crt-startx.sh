# CRT login (optional): logging in on tty1 through crt-login starts XFCE.
# Leaving XFCE ends the session and brings the login menu back; if XFCE can't
# start, crt-session shows why before going back.
case "$(tty 2>/dev/null)" in
    /dev/tty1)
        if [ -z "$DISPLAY" ] && [ -z "$WAYLAND_DISPLAY" ] && [ -e /etc/crt/enabled ] && [ -x /bin/crt-session ]; then
            exec /bin/crt-session
        fi
        ;;
esac
