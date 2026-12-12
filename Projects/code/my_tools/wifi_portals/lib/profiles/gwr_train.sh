#!/usr/bin/env bash
# ============================================================================
# Profile: GWR On-Board Train WiFi (Nomad Digital / CoovaChilli UAM)
# ============================================================================

PROFILE_NAME="GWR WiFi"
PROFILE_SSIDS=("GWR WiFi")

GWR_TRAIN_DOMAIN="gwr.passengerwifi.com"
GWR_TRAIN_URL="http://${GWR_TRAIN_DOMAIN}/"
GWR_PROBE_URL="http://www.msftconnecttest.com/connecttest.txt"

# Returns 0 if portal is active (needs auth), 1 if internet is working, 2 if signal dropout
profile_is_portal_active() {
    local status=0
    check_internet_generic || status=$?
    if [[ "${status}" -eq 0 ]]; then
        return 1 # Internet is working (no portal)
    elif [[ "${status}" -eq 1 ]]; then
        return 0 # Internet is blocked (portal active)
    else
        return 2 # Network/Signal failure
    fi
}

# Parse portal HTML for form submission details (form1) or secondary action (page2).
_gwr_parse_html() {
    local mode="${1}"
    local base_url="${2}"
    local html_file="${3}"

    python3 - "${mode}" "${base_url}" "${html_file}" << 'PYEOF'
import re
import sys
from html.parser import HTMLParser
from urllib.parse import urlencode, urljoin

mode, base_url, html_file = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    with open(html_file, "r", encoding="utf-8", errors="replace") as f:
        html = f.read()
except Exception:
    sys.exit(0)


class PortalParser(HTMLParser):
    def __init__(self):
        super().__init__()
        self.forms = []
        self._cur_form = None
        self.links = []
        self._cur_link = None
        self.meta_refresh = None

    def handle_starttag(self, tag, attrs):
        ad = {k.lower(): (v if v is not None else "") for k, v in attrs}
        t = tag.lower()
        if t == "form":
            self._cur_form = {
                "method": ad.get("method", "POST").upper(),
                "action": ad.get("action", ""),
                "class": ad.get("class", ""),
                "inputs": [],
            }
        elif t == "input" and self._cur_form is not None:
            name = ad.get("name", "")
            if not name:
                return
            itype = ad.get("type", "text").lower()
            val = ad.get("value", "")
            if itype == "checkbox":
                self._cur_form["inputs"].append((name, val if val else "1"))
            elif itype in ("hidden", "text", "email"):
                self._cur_form["inputs"].append((name, val))
        elif t == "a":
            self._cur_link = {
                "href": ad.get("href", ""),
                "class": ad.get("class", ""),
                "aria": ad.get("aria-label", ""),
                "text": "",
            }
        elif t == "meta":
            if ad.get("http-equiv", "").lower() == "refresh":
                m = re.search(r"url\s*=\s*([^;\"']+)", ad.get("content", ""), re.I)
                if m:
                    self.meta_refresh = m.group(1).strip()

    def handle_data(self, data):
        if self._cur_link is not None:
            self._cur_link["text"] += data

    def handle_endtag(self, tag):
        t = tag.lower()
        if t == "form" and self._cur_form is not None:
            self.forms.append(self._cur_form)
            self._cur_form = None
        elif t == "a" and self._cur_link is not None:
            self.links.append(self._cur_link)
            self._cur_link = None


p = PortalParser()
p.feed(html)


def resolve_action(action, fallback_base):
    if not action:
        return fallback_base
    resolved = urljoin(fallback_base, action)
    if (
        action.endswith("?")
        and "?" in fallback_base
        and "loginurl=" in fallback_base
        and "loginurl=" not in resolved
    ):
        q = fallback_base.split("?", 1)[1]
        resolved = resolved.rstrip("?") + "?" + q
    return resolved


if mode == "form1":
    target = None
    for f in p.forms:
        if "nomad_form_wrapper" in f["class"]:
            target = f
            break
    if target is None and p.forms:
        target = p.forms[0]
    if target:
        url = resolve_action(target["action"], base_url)
        print(f"{target['method']}|{url}|{urlencode(target['inputs'])}")

elif mode == "page2":
    for f in p.forms:
        in_dict = dict(f["inputs"])
        if in_dict.get("form_type") == "registration":
            continue
        url = resolve_action(f["action"], base_url)
        print(f"FORM|{f['method']}|{url}|{urlencode(f['inputs'])}")
        sys.exit(0)

    uam_match = re.search(r"https?://[0-9.]+:399[01]/[^\s\"'<>]+", html)
    if uam_match:
        print(f"LINK|{uam_match.group(0).replace('&amp;', '&')}")
        sys.exit(0)

    if p.meta_refresh:
        print(f"LINK|{urljoin(base_url, p.meta_refresh)}")
        sys.exit(0)

    for a in p.links:
        href = a["href"].strip()
        if not href or href.startswith(("#", "javascript:")) or href in ("/", "index.php"):
            continue
        label = f"{a['text']} {a['aria']}".lower()
        if any(k in label for k in ("access now", "access", "start browsing", "continue", "connect", "online")):
            print(f"LINK|{urljoin(base_url, href)}")
            sys.exit(0)

    for a in p.links:
        href = a["href"].strip()
        if not href or href.startswith(("#", "javascript:")) or href in ("/", "index.php"):
            continue
        if "nomad-button" in a["class"].lower():
            print(f"LINK|{urljoin(base_url, href)}")
            sys.exit(0)

    js_match = re.search(r"window\.location(?:\.href)?\s*=\s*[\"']([^\"']+)[\"']", html)
    if js_match:
        print(f"LINK|{urljoin(base_url, js_match.group(1))}")
        sys.exit(0)
PYEOF
}

profile_authenticate() {
    local iface cookie_file page1_file page2_file ua
    iface="$(get_wifi_interface)"
    cookie_file="/tmp/gwr_train_cookies_${$}.txt"
    page1_file="/tmp/gwr_train_page1_${$}.html"
    page2_file="/tmp/gwr_train_page2_snapshot.html"
    ua="Mozilla/5.0 (X11; Linux x86_64; rv:137.0) Gecko/20100101 Firefox/137.0"
    rm -f "${cookie_file}" "${page1_file}"

    # Step 1: Hit plain-HTTP probe so CoovaChilli (192.168.200.1:3991) redirects us
    # to index.php?loginurl=... with the mandatory UAM challenge, sessionid, and md.
    log "[${PROFILE_NAME}] Step 1: Triggering CoovaChilli UAM redirect..."
    local page1_url=""
    page1_url="$(curl -s -L -4 --max-time 10 --connect-timeout 5 \
        --interface "${iface}" \
        -b "${cookie_file}" -c "${cookie_file}" \
        -H "User-Agent: ${ua}" \
        -o "${page1_file}" -w '%{url_effective}' \
        "${GWR_PROBE_URL}" 2>/dev/null)" || true

    if [[ -s "${page1_file}" && "$(cat "${page1_file}")" == "Microsoft Connect Test" ]]; then
        rm -f "${cookie_file}" "${page1_file}"
        return 0
    fi

    # Fallback to IP-based HTTP probe (no DNS needed) if probe failed
    if [[ ! -s "${page1_file}" || "${page1_url}" != *"passengerwifi"* ]]; then
        page1_url="$(curl -s -L -4 --max-time 10 --connect-timeout 5 \
            --interface "${iface}" \
            -b "${cookie_file}" -c "${cookie_file}" \
            -H "User-Agent: ${ua}" \
            -o "${page1_file}" -w '%{url_effective}' \
            "http://1.1.1.1/" 2>/dev/null)" || true
    fi

    if [[ ! -s "${page1_file}" ]]; then
        log "[${PROFILE_NAME}] ERROR: Failed to capture portal page via UAM redirect"
        rm -f "${cookie_file}" "${page1_file}"
        return 1
    fi

    log "[${PROFILE_NAME}] Step 1 landed on: ${page1_url}"

    # Step 2: Parse and submit the registration form (preserving ?loginurl=...)
    local form1_spec form1_method form1_url form1_body
    form1_spec="$(_gwr_parse_html "form1" "${page1_url}" "${page1_file}")"
    if [[ -z "${form1_spec}" ]]; then
        log "[${PROFILE_NAME}] ERROR: Could not find registration form on ${page1_url}"
        rm -f "${cookie_file}" "${page1_file}"
        return 1
    fi

    IFS='|' read -r form1_method form1_url form1_body <<< "${form1_spec}"
    log "[${PROFILE_NAME}] Step 2: Submitting ${form1_method} to ${form1_url}..."

    local step2_meta step2_code step2_redir
    if [[ "${form1_method}" == "GET" ]]; then
        local get_sep="?"
        [[ "${form1_url}" == *"?"* ]] && get_sep="&"
        step2_meta="$(curl -s -o /tmp/gwr_train_step2_body.html -w '%{http_code}|%{redirect_url}' \
            --max-time 10 --connect-timeout 5 \
            --interface "${iface}" \
            -b "${cookie_file}" -c "${cookie_file}" \
            -H "Referer: ${page1_url}" \
            -H "User-Agent: ${ua}" \
            "${form1_url}${get_sep}${form1_body}" 2>/dev/null)" || true
    else
        step2_meta="$(curl -s -o /tmp/gwr_train_step2_body.html -w '%{http_code}|%{redirect_url}' \
            --max-time 10 --connect-timeout 5 \
            --interface "${iface}" \
            -b "${cookie_file}" -c "${cookie_file}" \
            -X POST "${form1_url}" \
            -H "Content-Type: application/x-www-form-urlencoded" \
            -H "Referer: ${page1_url}" \
            -H "User-Agent: ${ua}" \
            -d "${form1_body}" 2>/dev/null)" || true
    fi

    if [[ "${step2_meta}" == *"|"* ]]; then
        step2_code="${step2_meta%%|*}"
        step2_redir="${step2_meta#*|}"
    else
        step2_code="${step2_meta}"
        step2_redir=""
    fi

    log "[${PROFILE_NAME}] Step 2 response code: ${step2_code}, redirect: ${step2_redir:-'(none)'}"

    # Step 3: Follow redirect to success.php?loginurl=...
    local page2_url=""
    if [[ -n "${step2_redir}" ]]; then
        page2_url="$(curl -s -L -4 --max-time 10 --connect-timeout 5 \
            --interface "${iface}" \
            -b "${cookie_file}" -c "${cookie_file}" \
            -H "Referer: ${page1_url}" \
            -H "User-Agent: ${ua}" \
            -o "${page2_file}" -w '%{url_effective}' \
            "${step2_redir}" 2>/dev/null)" || true
    elif [[ -s /tmp/gwr_train_step2_body.html ]]; then
        cp /tmp/gwr_train_step2_body.html "${page2_file}"
        page2_url="${form1_url}"
    fi

    log "[${PROFILE_NAME}] Step 3 landed on: ${page2_url:-'(none)'}"

    # Step 4: Trigger the "Access Now" action / CoovaChilli UAM logon on success.php
    if [[ -s "${page2_file}" ]]; then
        local page2_spec
        page2_spec="$(_gwr_parse_html "page2" "${page2_url:-${GWR_TRAIN_URL}}" "${page2_file}")"
        log "[${PROFILE_NAME}] Step 4 action: ${page2_spec:-'(none)'}"

        if [[ "${page2_spec}" == FORM\|* ]]; then
            local _tag f2_method f2_url f2_body step4_meta step4_redir
            IFS='|' read -r _tag f2_method f2_url f2_body <<< "${page2_spec}"
            if [[ "${f2_method}" == "GET" ]]; then
                local sep="?"
                [[ "${f2_url}" == *"?"* ]] && sep="&"
                step4_meta="$(curl -s -L -4 --max-time 10 --connect-timeout 5 \
                    --interface "${iface}" \
                    -b "${cookie_file}" -c "${cookie_file}" \
                    -H "Referer: ${page2_url:-${GWR_TRAIN_URL}}" \
                    -H "User-Agent: ${ua}" \
                    -o /dev/null -w '%{http_code}|%{url_effective}' \
                    "${f2_url}${sep}${f2_body}" 2>/dev/null)" || true
            else
                step4_meta="$(curl -s -o /dev/null -w '%{http_code}|%{redirect_url}' \
                    --max-time 10 --connect-timeout 5 \
                    --interface "${iface}" \
                    -b "${cookie_file}" -c "${cookie_file}" \
                    -X POST "${f2_url}" \
                    -H "Content-Type: application/x-www-form-urlencoded" \
                    -H "Referer: ${page2_url:-${GWR_TRAIN_URL}}" \
                    -H "User-Agent: ${ua}" \
                    -d "${f2_body}" 2>/dev/null)" || true
                step4_redir="${step4_meta#*|}"
                if [[ -n "${step4_redir}" ]]; then
                    curl -s -L -4 --max-time 10 --connect-timeout 5 \
                        --interface "${iface}" \
                        -b "${cookie_file}" -c "${cookie_file}" \
                        -H "Referer: ${f2_url}" \
                        -H "User-Agent: ${ua}" \
                        -o /dev/null "${step4_redir}" 2>/dev/null || true
                fi
            fi
            log "[${PROFILE_NAME}] Step 4 form result: ${step4_meta}"

        elif [[ "${page2_spec}" == LINK\|* ]]; then
            local link_url="${page2_spec#LINK|}"
            local step4_meta
            step4_meta="$(curl -s -L -4 --max-time 10 --connect-timeout 5 \
                --interface "${iface}" \
                -b "${cookie_file}" -c "${cookie_file}" \
                -H "Referer: ${page2_url:-${GWR_TRAIN_URL}}" \
                -H "User-Agent: ${ua}" \
                -o /dev/null -w '%{http_code}|%{url_effective}' \
                "${link_url}" 2>/dev/null)" || true
            log "[${PROFILE_NAME}] Step 4 link result: ${step4_meta}"
        fi
    fi

    rm -f "${cookie_file}" "${page1_file}"
    sleep 2
    return 0
}
