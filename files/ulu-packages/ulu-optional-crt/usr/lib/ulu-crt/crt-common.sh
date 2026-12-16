# Shared by crt-login, crt-display and optional: the monitor profiles, the
# saved settings in /etc/crt/crt.conf and the mode timing math.
# Sourced, never run. Values are parsed, never sourced, because the login menu
# writes what was typed at an unauthenticated console.

CRT_CONF=/etc/crt/crt.conf

# The login console is always this mode (video= on the kernel command line)
CRT_CONSOLE_MODE="1024x768@60"

### SAVED SETTINGS ###

crt_defaults() {
    CRT_USERNAME=""
    CRT_MONITOR="hp-a4032a"        # hp-a4032a | sony-hmd-a400 | custom
    CRT_SETTING="recommended"      # max | recommended | lowest
    CRT_COLOR="white"              # white | amber | green | custom
    CRT_COLOR_HEX=""               # RRGGBB, used when CRT_COLOR=custom
    CRT_OUTPUT=""                  # xrandr output, empty = first connected
    CRT_CUSTOM_RESOLUTION=""       # WxH, or W alone with an aspect ratio
    CRT_CUSTOM_REFRESH=""          # Hz
    CRT_CUSTOM_HSYNC=""            # kHz range, e.g. 30-86
    CRT_CUSTOM_VREFRESH=""         # Hz range, e.g. 48-120
    CRT_CUSTOM_PIXCLOCK=""         # MHz
    CRT_CUSTOM_ASPECT=""           # e.g. 4:3
    CRT_CUSTOM_SYNC="separate"     # separate | composite | sog
    CRT_CUSTOM_POLARITY="auto"     # auto | +h+v | -h-v | +h-v | -h+v
}

# Field checks, shared by the loader and the menu
crt_valid_username()   { [[ "$1" =~ ^[a-z_][a-z0-9_-]{0,31}\$?$ ]]; }
crt_valid_hex()        { [[ "$1" =~ ^[0-9A-Fa-f]{6}$ ]]; }
crt_valid_number()     { [[ "$1" =~ ^[0-9]{1,4}(\.[0-9]{1,3})?$ ]]; }
crt_valid_range()      { [[ "$1" =~ ^[0-9]{1,4}(\.[0-9]{1,3})?-[0-9]{1,4}(\.[0-9]{1,3})?$ ]]; }
crt_valid_aspect()     { [[ "$1" =~ ^[0-9]{1,2}:[0-9]{1,2}$ ]] && [[ "${1#*:}" != 0 ]]; }
crt_valid_resolution() { [[ "$1" =~ ^[0-9]{3,4}(x[0-9]{3,4})?$ ]]; }
crt_valid_output()     { [[ "$1" =~ ^[A-Za-z0-9._-]{1,32}$ ]]; }

crt_load() {
    local key value

    crt_defaults
    [ -r "$CRT_CONF" ] || return 0

    while IFS='=' read -r key value; do
        case "$key" in
            USERNAME)   crt_valid_username "$value" && CRT_USERNAME="$value" ;;
            MONITOR)    [[ "$value" =~ ^(hp-a4032a|sony-hmd-a400|custom)$ ]] && CRT_MONITOR="$value" ;;
            SETTING)    [[ "$value" =~ ^(max|recommended|lowest)$ ]] && CRT_SETTING="$value" ;;
            COLOR)      [[ "$value" =~ ^(white|amber|green|custom)$ ]] && CRT_COLOR="$value" ;;
            COLOR_HEX)  crt_valid_hex "$value" && CRT_COLOR_HEX="${value^^}" ;;
            OUTPUT)     crt_valid_output "$value" && CRT_OUTPUT="$value" ;;
            CUSTOM_RESOLUTION) crt_valid_resolution "$value" && CRT_CUSTOM_RESOLUTION="$value" ;;
            CUSTOM_REFRESH)    crt_valid_number "$value" && CRT_CUSTOM_REFRESH="$value" ;;
            CUSTOM_HSYNC)      crt_valid_range "$value" && CRT_CUSTOM_HSYNC="$value" ;;
            CUSTOM_VREFRESH)   crt_valid_range "$value" && CRT_CUSTOM_VREFRESH="$value" ;;
            CUSTOM_PIXCLOCK)   crt_valid_number "$value" && CRT_CUSTOM_PIXCLOCK="$value" ;;
            CUSTOM_ASPECT)     crt_valid_aspect "$value" && CRT_CUSTOM_ASPECT="$value" ;;
            CUSTOM_SYNC)       [[ "$value" =~ ^(separate|composite|sog)$ ]] && CRT_CUSTOM_SYNC="$value" ;;
            CUSTOM_POLARITY)   [[ "$value" =~ ^(auto|\+h\+v|-h-v|\+h-v|-h\+v)$ ]] && CRT_CUSTOM_POLARITY="$value" ;;
        esac
    done < "$CRT_CONF"

    # A custom colour with no valid hex falls back to the default
    [ "$CRT_COLOR" = custom ] && [ -z "$CRT_COLOR_HEX" ] && CRT_COLOR="white"
    return 0
}

crt_save() {
    local dir tmp
    dir=$(dirname "$CRT_CONF")
    install -d -m 755 "$dir" || return 1
    tmp=$(mktemp "$CRT_CONF.XXXXXX") || return 1
    {
        echo "# CRT settings, written by crt-login and optional. Change them from the"
        echo "# Settings entry of the login menu; values that don't validate are ignored."
        echo "USERNAME=$CRT_USERNAME"
        echo "MONITOR=$CRT_MONITOR"
        echo "SETTING=$CRT_SETTING"
        echo "COLOR=$CRT_COLOR"
        echo "COLOR_HEX=$CRT_COLOR_HEX"
        echo "OUTPUT=$CRT_OUTPUT"
        echo "CUSTOM_RESOLUTION=$CRT_CUSTOM_RESOLUTION"
        echo "CUSTOM_REFRESH=$CRT_CUSTOM_REFRESH"
        echo "CUSTOM_HSYNC=$CRT_CUSTOM_HSYNC"
        echo "CUSTOM_VREFRESH=$CRT_CUSTOM_VREFRESH"
        echo "CUSTOM_PIXCLOCK=$CRT_CUSTOM_PIXCLOCK"
        echo "CUSTOM_ASPECT=$CRT_CUSTOM_ASPECT"
        echo "CUSTOM_SYNC=$CRT_CUSTOM_SYNC"
        echo "CUSTOM_POLARITY=$CRT_CUSTOM_POLARITY"
    } > "$tmp" && chmod 644 "$tmp" && mv -f "$tmp" "$CRT_CONF"
}

### LABELS ###

crt_monitor_label() {
    case "$1" in
        hp-a4032a)     echo "HP A4032A" ;;
        sony-hmd-a400) echo "Sony HMD-A400" ;;
        custom)        echo "Custom" ;;
    esac
}

crt_setting_label() {
    case "$1" in
        max)         echo "Max" ;;
        recommended) echo "Recommended" ;;
        lowest)      echo "Lowest" ;;
    esac
}

# Text colour for the login console, as RRGGBB
crt_color_hex() {
    case "$CRT_COLOR" in
        amber)  echo "FFB000" ;;
        green)  echo "33FF33" ;;
        custom) echo "${CRT_COLOR_HEX:-FFFFFF}" ;;
        *)      echo "FFFFFF" ;;
    esac
}

### MODE TIMINGS ###

# VESA GTF timings (the formula CRTs of this era were built around), the same
# numbers as xorg's gtf(1). Prints: clock hdisp hss hse htotal vdisp vss vse vtotal
crt_gtf() {
    awk -v h="$1" -v v="$2" -v freq="$3" 'function rnd(x) { return int(x + 0.5) }
    BEGIN {
        CELL = 8; MIN_PORCH = 1; V_SYNC = 3; H_SYNC_PCT = 8; MIN_VSYNC_BP = 550
        C_PRIME = 30; M_PRIME = 300
        hp = rnd(h / CELL) * CELL
        h_period_est = ((1 / freq) - MIN_VSYNC_BP / 1000000) / (v + MIN_PORCH) * 1000000
        vsync_bp = rnd(MIN_VSYNC_BP / h_period_est)
        vtotal = v + vsync_bp + MIN_PORCH
        v_field_est = 1 / h_period_est / vtotal * 1000000
        h_period = h_period_est / (freq / v_field_est)
        duty = C_PRIME - (M_PRIME * h_period / 1000)
        h_blank = rnd(hp * duty / (100 - duty) / (2 * CELL)) * (2 * CELL)
        htotal = hp + h_blank
        clock = htotal / h_period
        h_sync = rnd(H_SYNC_PCT / 100 * htotal / CELL) * CELL
        h_fp = h_blank / 2 - h_sync
        printf "%.2f %d %d %d %d %d %d %d %d\n", clock, hp, hp + h_fp, hp + h_fp + h_sync, htotal,
               v, v + MIN_PORCH, v + MIN_PORCH + V_SYNC, vtotal
    }'
}

# Factory preset timings from the monitor manuals. VESA DMT where the manual
# lists a VESA mode, GTF for 1280x1024@72 (no DMT exists for it).
# Prints: description|timings|flags
crt_preset() {
    local dmt_640="25.175 640 656 752 800 480 490 492 525|-hsync -vsync"
    case "$1:$2" in
        hp-a4032a:max)
            echo "1280x1024 @ 75 Hz|135.00 1280 1296 1440 1688 1024 1025 1028 1066|+hsync +vsync" ;;
        hp-a4032a:recommended|sony-hmd-a400:recommended)
            echo "1280x1024 @ 72 Hz|$(crt_gtf 1280 1024 72)|-hsync +vsync" ;;
        hp-a4032a:lowest|sony-hmd-a400:lowest)
            echo "640x480 @ 60 Hz|$dmt_640" ;;
        sony-hmd-a400:max)
            echo "1600x1200 @ 60 Hz|162.00 1600 1664 1856 2160 1200 1201 1204 1250|+hsync +vsync" ;;
        *) return 1 ;;
    esac
}

# Limits the manuals give, for the menus: hsync kHz|vrefresh Hz|max pixel clock MHz
crt_limits() {
    case "$1" in
        # The A4032A manual lists presets only; these are the range those presets span
        hp-a4032a)     echo "31.5-80|60-75|135" ;;
        sony-hmd-a400) echo "30-86|48-120|162" ;;
    esac
}

# kHz and Hz a modeline produces: prints "hsync_khz vrefresh_hz"
crt_rates() {
    awk -v c="$1" -v ht="$5" -v vt="$9" 'BEGIN { printf "%.2f %.2f\n", c * 1000 / ht, c * 1000000 / (ht * vt) }'
}

# $1 value, $2 "lo-hi": true when lo <= value <= hi
crt_in_range() {
    awk -v x="$1" -v r="$2" 'BEGIN { split(r, a, "-"); exit !(x + 0 >= a[1] + 0 && x + 0 <= a[2] + 0) }'
}

# Work out the mode for the saved profile. Sets CRT_MODE_NAME, CRT_MODE_DESC,
# CRT_MODE_TIMINGS and CRT_MODE_FLAGS. Returns 1 with CRT_ERROR set when the
# custom profile is incomplete or outside the limits typed in for it.
crt_mode() {
    local line w h r timings flags rates hs vr sum
    CRT_ERROR=""

    if [ "$CRT_MONITOR" != custom ]; then
        line=$(crt_preset "$CRT_MONITOR" "$CRT_SETTING") || { CRT_ERROR="unknown profile"; return 1; }
        CRT_MODE_DESC="${line%%|*}"
        line="${line#*|}"
        CRT_MODE_TIMINGS="${line%%|*}"
        CRT_MODE_FLAGS="${line#*|}"
        set -- $CRT_MODE_TIMINGS
        CRT_MODE_NAME="ulu_${2}x${6}_$(crt_rates "$@" | awk '{printf "%d", $2 + 0.5}')"
        return 0
    fi

    if [ -z "$CRT_CUSTOM_RESOLUTION" ] || [ -z "$CRT_CUSTOM_REFRESH" ]; then
        CRT_ERROR="Custom needs a Resolution and a Refresh Rate"
        return 1
    fi

    w="${CRT_CUSTOM_RESOLUTION%%x*}"
    if [[ "$CRT_CUSTOM_RESOLUTION" == *x* ]]; then
        h="${CRT_CUSTOM_RESOLUTION#*x}"
    elif [ -n "$CRT_CUSTOM_ASPECT" ]; then
        # Width alone: the height comes from the aspect ratio
        h=$(( w * ${CRT_CUSTOM_ASPECT#*:} / ${CRT_CUSTOM_ASPECT%%:*} ))
    else
        CRT_ERROR="Resolution needs WxH, or a width plus an Aspect Ratio"
        return 1
    fi
    r="$CRT_CUSTOM_REFRESH"
    w=$((10#$w)); h=$((10#$h))

    if [ "$w" -lt 320 ] || [ "$h" -lt 200 ] || [ "$w" -gt 4096 ] || [ "$h" -gt 4096 ]; then
        CRT_ERROR="Resolution ${w}x${h} is out of range"
        return 1
    fi
    if ! crt_in_range "$r" "40-200"; then
        CRT_ERROR="Refresh Rate $r Hz is out of range (40-200)"
        return 1
    fi

    timings=$(crt_gtf "$w" "$h" "$r")
    rates=$(crt_rates $timings)
    hs="${rates% *}"; vr="${rates#* }"

    if [ -n "$CRT_CUSTOM_HSYNC" ] && ! crt_in_range "$hs" "$CRT_CUSTOM_HSYNC"; then
        CRT_ERROR="${w}x${h} @ $r Hz needs $hs kHz, outside Horizontal Sync $CRT_CUSTOM_HSYNC kHz"
        return 1
    fi
    if [ -n "$CRT_CUSTOM_VREFRESH" ] && ! crt_in_range "$vr" "$CRT_CUSTOM_VREFRESH"; then
        CRT_ERROR="$vr Hz is outside Vertical Refresh Rate $CRT_CUSTOM_VREFRESH Hz"
        return 1
    fi
    if [ -n "$CRT_CUSTOM_PIXCLOCK" ] && ! crt_in_range "${timings%% *}" "0-$CRT_CUSTOM_PIXCLOCK"; then
        CRT_ERROR="${w}x${h} @ $r Hz needs ${timings%% *} MHz, over the $CRT_CUSTOM_PIXCLOCK MHz Maximum Pixel Clock"
        return 1
    fi

    case "$CRT_CUSTOM_POLARITY" in
        +h+v) flags="+hsync +vsync" ;;
        -h-v) flags="-hsync -vsync" ;;
        +h-v) flags="+hsync -vsync" ;;
        -h+v) flags="-hsync +vsync" ;;
        *)    flags="-hsync +vsync" ;;   # GTF's own polarity
    esac
    # Sync on green is wired in the cable/adapter: xrandr has no flag for it
    [ "$CRT_CUSTOM_SYNC" = composite ] && flags="$flags +csync"

    # The name carries a checksum so a changed custom mode never reuses stale timings
    sum=$(printf '%s %s' "$timings" "$flags" | cksum | cut -c1-6)
    CRT_MODE_NAME="ulu_custom_${w}x${h}_${sum}"
    CRT_MODE_DESC="${w}x${h} @ $r Hz ($hs kHz)"
    CRT_MODE_TIMINGS="$timings"
    CRT_MODE_FLAGS="$flags"
}
