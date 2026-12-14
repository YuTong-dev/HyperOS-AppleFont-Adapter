# HyperOS-AppleFont-Adapter — POSIX/BusyBox AWK XML Patcher
# Dynamically adapts HyperOS 2/3 (Android 15/16) & MIUI/AOSP font configs
# for Apple PingFang (SC/TC/HK), SF Pro Display, and SF Mono.
#
# Variables passed via -v:
#   mode              : "familyset" or "customization"
#   enable_sfpro      : 0 or 1
#   enable_sfmono     : 0 or 1
#   enable_pingfang   : 0 or 1
#   sfpro_italic      : 0 or 1
#   sfmono_italic     : 0 or 1
#   sf_100 .. sf_900  : resolved normal SF-Pro-Display filenames
#   sfi_100 .. sfi_900: resolved italic SF-Pro-Display filenames
#   sm_100 .. sm_900  : resolved normal SF-Mono filenames
#   smi_100 .. smi_900: resolved italic SF-Mono filenames

BEGIN {
    skip_injected = 0
    skip_family = 0
    buffering = 0
    buf_kind = ""
    buf_lang = ""
    buf_indent = ""
    buf_count = 0
    done_zh_hans = 0
    done_zh_hant = 0
    done_zh_hk = 0

    # Sensible defaults when invoked standalone without explicit weight map
    if (sf_100 == "") sf_100 = "SF-Pro-Display-Ultralight.otf"
    if (sf_200 == "") sf_200 = "SF-Pro-Display-Thin.otf"
    if (sf_300 == "") sf_300 = "SF-Pro-Display-Light.otf"
    if (sf_400 == "") sf_400 = "SF-Pro-Display-Regular.otf"
    if (sf_500 == "") sf_500 = "SF-Pro-Display-Medium.otf"
    if (sf_600 == "") sf_600 = "SF-Pro-Display-Semibold.otf"
    if (sf_700 == "") sf_700 = "SF-Pro-Display-Bold.otf"
    if (sf_800 == "") sf_800 = "SF-Pro-Display-Heavy.otf"
    if (sf_900 == "") sf_900 = "SF-Pro-Display-Black.otf"

    if (sfi_100 == "") sfi_100 = "SF-Pro-Display-UltralightItalic.otf"
    if (sfi_200 == "") sfi_200 = "SF-Pro-Display-ThinItalic.otf"
    if (sfi_300 == "") sfi_300 = "SF-Pro-Display-LightItalic.otf"
    if (sfi_400 == "") sfi_400 = "SF-Pro-Display-RegularItalic.otf"
    if (sfi_500 == "") sfi_500 = "SF-Pro-Display-MediumItalic.otf"
    if (sfi_600 == "") sfi_600 = "SF-Pro-Display-SemiboldItalic.otf"
    if (sfi_700 == "") sfi_700 = "SF-Pro-Display-BoldItalic.otf"
    if (sfi_800 == "") sfi_800 = "SF-Pro-Display-HeavyItalic.otf"
    if (sfi_900 == "") sfi_900 = "SF-Pro-Display-BlackItalic.otf"

    if (sm_100 == "") sm_100 = "SF-Mono-Light.otf"
    if (sm_300 == "") sm_300 = "SF-Mono-Light.otf"
    if (sm_400 == "") sm_400 = "SF-Mono-Regular.otf"
    if (sm_500 == "") sm_500 = "SF-Mono-Medium.otf"
    if (sm_600 == "") sm_600 = "SF-Mono-Semibold.otf"
    if (sm_700 == "") sm_700 = "SF-Mono-Bold.otf"
    if (sm_900 == "") sm_900 = "SF-Mono-Heavy.otf"

    if (smi_100 == "") smi_100 = "SF-Mono-LightItalic.otf"
    if (smi_300 == "") smi_300 = "SF-Mono-LightItalic.otf"
    if (smi_400 == "") smi_400 = "SF-Mono-RegularItalic.otf"
    if (smi_500 == "") smi_500 = "SF-Mono-MediumItalic.otf"
    if (smi_600 == "") smi_600 = "SF-Mono-SemiboldItalic.otf"
    if (smi_700 == "") smi_700 = "SF-Mono-BoldItalic.otf"
    if (smi_900 == "") smi_900 = "SF-Mono-HeavyItalic.otf"
}

function get_indent(s,    n) {
    match(s, /^[ \t]*/)
    return substr(s, 1, RLENGTH)
}

function get_attr(line, attr,    pat, rest, pos) {
    pat = attr "=\""
    pos = index(line, pat)
    if (pos == 0) return ""
    rest = substr(line, pos + length(pat))
    pos = index(rest, "\"")
    if (pos == 0) return ""
    return substr(rest, 1, pos - 1)
}

function emit_sfpro(ind) {
    print ind "<family name=\"sans-serif\">"
    print ind "    <font weight=\"100\" style=\"normal\">" sf_100 "</font>"
    print ind "    <font weight=\"200\" style=\"normal\">" sf_200 "</font>"
    print ind "    <font weight=\"300\" style=\"normal\">" sf_300 "</font>"
    print ind "    <font weight=\"350\" style=\"normal\">" sf_400 "</font>"
    print ind "    <font weight=\"400\" style=\"normal\">" sf_400 "</font>"
    print ind "    <font weight=\"500\" style=\"normal\">" sf_500 "</font>"
    print ind "    <font weight=\"600\" style=\"normal\">" sf_600 "</font>"
    print ind "    <font weight=\"700\" style=\"normal\">" sf_700 "</font>"
    print ind "    <font weight=\"800\" style=\"normal\">" sf_800 "</font>"
    print ind "    <font weight=\"900\" style=\"normal\">" sf_900 "</font>"
    print ind "    <font weight=\"950\" style=\"normal\">" sf_900 "</font>"
    if (sfpro_italic + 0 == 1) {
        print ind "    <font weight=\"100\" style=\"italic\">" sfi_100 "</font>"
        print ind "    <font weight=\"200\" style=\"italic\">" sfi_200 "</font>"
        print ind "    <font weight=\"300\" style=\"italic\">" sfi_300 "</font>"
        print ind "    <font weight=\"400\" style=\"italic\">" sfi_400 "</font>"
        print ind "    <font weight=\"500\" style=\"italic\">" sfi_500 "</font>"
        print ind "    <font weight=\"600\" style=\"italic\">" sfi_600 "</font>"
        print ind "    <font weight=\"700\" style=\"italic\">" sfi_700 "</font>"
        print ind "    <font weight=\"800\" style=\"italic\">" sfi_800 "</font>"
        print ind "    <font weight=\"900\" style=\"italic\">" sfi_900 "</font>"
    }
    print ind "</family>"
}

function emit_sfmono(ind) {
    print ind "<family name=\"monospace\">"
    print ind "    <font weight=\"100\" style=\"normal\">" sm_100 "</font>"
    print ind "    <font weight=\"300\" style=\"normal\">" sm_300 "</font>"
    print ind "    <font weight=\"400\" style=\"normal\">" sm_400 "</font>"
    print ind "    <font weight=\"500\" style=\"normal\">" sm_500 "</font>"
    print ind "    <font weight=\"600\" style=\"normal\">" sm_600 "</font>"
    print ind "    <font weight=\"700\" style=\"normal\">" sm_700 "</font>"
    print ind "    <font weight=\"900\" style=\"normal\">" sm_900 "</font>"
    if (sfmono_italic + 0 == 1) {
        print ind "    <font weight=\"100\" style=\"italic\">" smi_100 "</font>"
        print ind "    <font weight=\"300\" style=\"italic\">" smi_300 "</font>"
        print ind "    <font weight=\"400\" style=\"italic\">" smi_400 "</font>"
        print ind "    <font weight=\"500\" style=\"italic\">" smi_500 "</font>"
        print ind "    <font weight=\"600\" style=\"italic\">" smi_600 "</font>"
        print ind "    <font weight=\"700\" style=\"italic\">" smi_700 "</font>"
        print ind "    <font weight=\"900\" style=\"italic\">" smi_900 "</font>"
    }
    print ind "</family>"
}

# PingFang.ttc standard 36-face index layout:
#   HK: Ultralight=15, Thin=12, Light=9,  Regular=0, Medium=3, Semibold=6
#   TC: Ultralight=16, Thin=13, Light=10, Regular=1, Medium=4, Semibold=7
#   SC: Ultralight=17, Thin=14, Light=11, Regular=2, Medium=5, Semibold=8
function emit_pingfang(ind, lang_attr, variant,    i100, i200, i300, i400, i500, i600) {
    if (variant == "SC") {
        i100 = 17; i200 = 14; i300 = 11; i400 = 2; i500 = 5; i600 = 8
    } else if (variant == "HK") {
        i100 = 15; i200 = 12; i300 = 9;  i400 = 0; i500 = 3; i600 = 6
    } else {
        i100 = 16; i200 = 13; i300 = 10; i400 = 1; i500 = 4; i600 = 7
    }
    print ind "<!-- HyperOS-AppleFont-Adapter:BEGIN " variant " -->"
    print ind "<family lang=\"" lang_attr "\">"
    print ind "    <font weight=\"100\" style=\"normal\" index=\"" i100 "\">PingFang.ttc</font>"
    print ind "    <font weight=\"200\" style=\"normal\" index=\"" i200 "\">PingFang.ttc</font>"
    print ind "    <font weight=\"300\" style=\"normal\" index=\"" i300 "\">PingFang.ttc</font>"
    print ind "    <font weight=\"350\" style=\"normal\" index=\"" i400 "\">PingFang.ttc</font>"
    print ind "    <font weight=\"400\" style=\"normal\" index=\"" i400 "\">PingFang.ttc</font>"
    print ind "    <font weight=\"500\" style=\"normal\" index=\"" i500 "\">PingFang.ttc</font>"
    print ind "    <font weight=\"600\" style=\"normal\" index=\"" i600 "\">PingFang.ttc</font>"
    print ind "    <font weight=\"700\" style=\"normal\" index=\"" i600 "\">PingFang.ttc</font>"
    print ind "    <font weight=\"800\" style=\"normal\" index=\"" i600 "\">PingFang.ttc</font>"
    print ind "    <font weight=\"900\" style=\"normal\" index=\"" i600 "\">PingFang.ttc</font>"
    print ind "    <font weight=\"950\" style=\"normal\" index=\"" i600 "\">PingFang.ttc</font>"
    print ind "</family>"
    print ind "<!-- HyperOS-AppleFont-Adapter:END " variant " -->"
}

function flush_zh_buffer(    i, has_pingfang) {
    has_pingfang = 0
    for (i = 1; i <= buf_count; i++) {
        if (index(buf[i], "PingFang.ttc") > 0) {
            has_pingfang = 1
            break
        }
    }
    if (buf_kind == "SC") {
        if (done_zh_hans == 0) {
            emit_pingfang(buf_indent, buf_lang, "SC")
            done_zh_hans = 1
        }
    } else if (buf_kind == "HK") {
        if (done_zh_hk == 0) {
            emit_pingfang(buf_indent, buf_lang, "HK")
            done_zh_hk = 1
        }
    } else if (buf_kind == "TC") {
        if (done_zh_hant == 0) {
            emit_pingfang(buf_indent, buf_lang, "TC")
            done_zh_hant = 1
        }
    }
    # Only keep the original family if it was NOT a previously injected PingFang block
    if (!has_pingfang) {
        for (i = 1; i <= buf_count; i++) {
            print buf[i]
        }
    }
    buffering = 0
    buf_count = 0
    buf_kind = ""
    buf_lang = ""
    buf_indent = ""
}

{
    # Strip trailing CR if any
    sub(/\r$/, "")

    # Idempotency: strip any previously injected marked blocks
    if (index($0, "<!-- HyperOS-AppleFont-Adapter:BEGIN") > 0) {
        skip_injected = 1
        next
    }
    if (skip_injected) {
        if (index($0, "<!-- HyperOS-AppleFont-Adapter:END") > 0) {
            skip_injected = 0
        }
        next
    }
    if (index($0, "<!-- HyperOS-AppleFont-Adapter:removed") > 0) {
        next
    }

    # Currently skipping a replaced or removed <family>...</family> block
    if (skip_family) {
        if (index($0, "</family>") > 0) {
            skip_family = 0
        }
        next
    }

    # Currently buffering a candidate zh <family>...</family> block
    if (buffering) {
        buf_count++
        buf[buf_count] = $0
        if (index($0, "</family>") > 0) {
            flush_zh_buffer()
        }
        next
    }

    # Mode 1: /product/etc/mi_fonts_customization.xml (or fonts_customization.xml)
    if (mode == "customization") {
        if ($0 ~ /<family[ \t]/ &&
            index($0, "customizationType=\"new-locale-family\"") > 0 &&
            index($0, "operation=\"prepend\"") > 0) {
            lang = get_attr($0, "lang")
            remove_it = 0
            if ((enable_sfpro + 0 == 1) && lang == "en") {
                remove_it = 1
            } else if ((enable_pingfang + 0 == 1) && ( \
                lang == "zh-Hans" || \
                lang == "zh-Hant" || \
                lang == "zh-Hant,zh-Bopo" || \
                lang == "zh-Hant zh-Bopo" || \
                lang == "zh-Bopo" || \
                lang == "zh-Hant-HK" || \
                lang == "zh-HK" )) {
                remove_it = 1
            }
            if (remove_it) {
                if (index($0, "</family>") == 0) {
                    skip_family = 1
                }
                next
            }
        }
        print $0
        next
    }

    # Mode 2: familyset XML (hyper_font_fallback.xml, hyper_fonts.xml, miui_font_fallback.xml, fonts.xml, etc.)
    if ($0 ~ /<family[ \t]/) {
        fam_name = get_attr($0, "name")
        fam_lang = get_attr($0, "lang")
        fam_variant = get_attr($0, "variant")

        if ((enable_sfpro + 0 == 1) && fam_name == "sans-serif") {
            emit_sfpro(get_indent($0))
            if (index($0, "</family>") == 0) {
                skip_family = 1
            }
            next
        }

        if ((enable_sfmono + 0 == 1) && fam_name == "monospace") {
            emit_sfmono(get_indent($0))
            if (index($0, "</family>") == 0) {
                skip_family = 1
            }
            next
        }

        if ((enable_pingfang + 0 == 1) && fam_lang != "" && fam_variant == "") {
            kind = ""
            if (fam_lang == "zh-Hans" && done_zh_hans == 0) {
                kind = "SC"
            } else if ((fam_lang == "zh-Hant-HK" || fam_lang == "zh-HK") && done_zh_hk == 0) {
                kind = "HK"
            } else if ((fam_lang == "zh-Hant,zh-Bopo" || fam_lang == "zh-Hant zh-Bopo" || fam_lang == "zh-Hant" || fam_lang == "zh-Bopo") && done_zh_hant == 0) {
                kind = "TC"
            }
            if (kind != "") {
                buffering = 1
                buf_kind = kind
                buf_lang = fam_lang
                buf_indent = get_indent($0)
                buf_count = 1
                buf[1] = $0
                if (index($0, "</family>") > 0) {
                    flush_zh_buffer()
                }
                next
            }
        }
    }

    print $0
}

END {
    if (buffering) {
        flush_zh_buffer()
    }
}
