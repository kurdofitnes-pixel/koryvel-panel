#!/usr/bin/env bash
set -euo pipefail

KORYVEL_REPO="${KORYVEL_REPO:-kurdofitnes-pixel/koryvel-panel}"

INSTALL_ROOT=/opt/koryvel
CONFIG_DIR=/etc/koryvel
DATA_DIR=/var/lib/koryvel
CONFIG_FILE=/etc/koryvel/panel.conf
SERVICE_FILE=/etc/systemd/system/koryvel.service
CLI_FILE=/usr/local/bin/koryvel
ASSET=koryvel-panel-linux-amd64.tar.gz
TMP=""

die() { printf 'Error: %s\n' "$*" >&2; exit 1; }
info() { printf '==> %s\n' "$*"; }
cleanup() { if [[ -n "$TMP" && -d "$TMP" ]]; then rm -rf -- "$TMP"; fi; }

usage() {
  cat <<'EOF'
Koryvel Panel installer

Usage: install.sh [options]
  --port PORT          Use a specific panel port (first installation)
  --public-host HOST   Public IP address or hostname of this server
  --bind ADDRESS       Listening address (default: 0.0.0.0)
  --update             Update an existing installation
  --help               Show this help

Environment:
  KORYVEL_PORT         Same as --port
  KORYVEL_PUBLIC_HOST  Same as --public-host
  KORYVEL_BIND         Same as --bind
  KORYVEL_PUBLIC_URL   Full public URL, for example https://panel.example.com
EOF
}

fetch() {
  curl --fail --silent --show-error --location --retry 3 --connect-timeout 15 \
    --proto '=https' --proto-redir '=https' --tlsv1.2 "$@"
}

valid_port() {
  [[ "$1" =~ ^[0-9]{1,5}$ ]] && (( 10#$1 >= 1 && 10#$1 <= 65535 ))
}

port_in_use() {
  local p="$1"
  if command -v ss >/dev/null 2>&1; then
    [[ -n "$(ss -H -ltn "sport = :$p" 2>/dev/null)" ]]
  else
    (echo > "/dev/tcp/127.0.0.1/$p") >/dev/null 2>&1
  fi
}

random_hex() { openssl rand -hex "$1"; }

get_conf() {
  local key="$1"
  [[ -f "$CONFIG_FILE" ]] || return 0
  awk -v k="$key" 'index($0, k "=") == 1 { v=substr($0, length(k)+2) } END { print v }' "$CONFIG_FILE"
}

ensure_deps() {
  local missing=()
  command -v curl >/dev/null 2>&1 || missing+=(curl)
  command -v tar >/dev/null 2>&1 || missing+=(tar)
  command -v unzip >/dev/null 2>&1 || missing+=(unzip)
  command -v openssl >/dev/null 2>&1 || missing+=(openssl)
  command -v sha256sum >/dev/null 2>&1 || missing+=(coreutils)
  [[ -s /etc/ssl/certs/ca-certificates.crt || -s /etc/pki/tls/certs/ca-bundle.crt ]] || missing+=(ca-certificates)
  (( ${#missing[@]} == 0 )) && return 0

  info "Installing required system packages: ${missing[*]}"
  if command -v apt-get >/dev/null 2>&1; then
    apt-get update -qq
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${missing[@]}"
  elif command -v dnf >/dev/null 2>&1; then
    dnf install -y "${missing[@]}"
  elif command -v yum >/dev/null 2>&1; then
    yum install -y "${missing[@]}"
  else
    die "Install the missing packages and run the installer again: ${missing[*]}"
  fi
}

latest_tag() {
  local repo="$1" body tag
  body="$(fetch -H 'Accept: application/vnd.github+json' "https://api.github.com/repos/$repo/releases/latest")" \
    || die "Could not read the latest release of $repo from GitHub."
  tag="$(printf '%s\n' "$body" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
  [[ "$tag" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || die "GitHub returned an invalid release tag."
  printf '%s' "$tag"
}

verify_download() {
  local dir="$1" expected actual count
  count="$(awk -v f="$ASSET" '$2 == f || $2 == "*" f { n++ } END { print n+0 }' "$dir/SHA256SUMS.txt")"
  [[ "$count" == 1 ]] || die "SHA256SUMS.txt does not contain exactly one entry for $ASSET."
  expected="$(awk -v f="$ASSET" '$2 == f || $2 == "*" f { print tolower($1) }' "$dir/SHA256SUMS.txt")"
  [[ "$expected" =~ ^[0-9a-f]{64}$ ]] || die "Invalid SHA-256 checksum file."
  actual="$(sha256sum "$dir/$ASSET" | awk '{print $1}')"
  [[ "$actual" == "$expected" ]] || die "SHA-256 verification failed. Nothing was installed."
  info "SHA-256 checksum verified."
}

safe_extract() {
  local archive="$1" dest="$2"
  tar -tzf "$archive" > "$TMP/archive-list" || die "Invalid release archive."
  if awk 'BEGIN { bad=0 } substr($0,1,1) == "/" { bad=1 } { n=split($0,a,"/"); for(i=1;i<=n;i++) if(a[i]=="..") bad=1 } END { exit bad ? 0 : 1 }' "$TMP/archive-list"; then
    die "Release archive contains unsafe paths."
  fi
  if tar -tvzf "$archive" | awk 'substr($0,1,1) != "-" && substr($0,1,1) != "d" { bad=1 } END { exit bad ? 0 : 1 }'; then
    die "Release archive contains unsupported links or special files."
  fi
  mkdir -p "$dest"
  tar --no-same-owner --no-same-permissions -xzf "$archive" -C "$dest"
  [[ -f "$dest/koryvel-panel" && -f "$dest/web/index.html" && -f "$dest/koryvel" ]] \
    || die "Release archive is incomplete."
}

install_xray() {
  if [[ -x /usr/local/bin/xray ]] || command -v xray >/dev/null 2>&1; then
    info "Existing Xray installation found; keeping it unchanged."
    return 0
  fi
  local tag base expected actual
  info "Installing Xray from the official XTLS/Xray-core releases."
  tag="$(latest_tag XTLS/Xray-core)"
  base="https://github.com/XTLS/Xray-core/releases/download/$tag"
  mkdir -p "$TMP/xray"
  fetch -o "$TMP/xray/Xray-linux-64.zip" "$base/Xray-linux-64.zip"
  fetch -o "$TMP/xray/Xray-linux-64.zip.dgst" "$base/Xray-linux-64.zip.dgst"
  expected="$(sed -n 's/^SHA2\{0,1\}-256[[:space:]]*=[[:space:]]*\([0-9A-Fa-f]\{64\}\).*/\1/p' "$TMP/xray/Xray-linux-64.zip.dgst" | head -n 1 | tr 'A-F' 'a-f')"
  [[ "$expected" =~ ^[0-9a-f]{64}$ ]] || die "Could not read the Xray SHA-256 checksum."
  actual="$(sha256sum "$TMP/xray/Xray-linux-64.zip" | awk '{print $1}')"
  [[ "$actual" == "$expected" ]] || die "Xray SHA-256 verification failed."
  unzip -q "$TMP/xray/Xray-linux-64.zip" xray geoip.dat geosite.dat -d "$TMP/xray"
  install -d -m 755 /usr/local/bin /usr/local/share/xray
  install -m 755 "$TMP/xray/xray" /usr/local/bin/xray
  install -m 644 "$TMP/xray/geoip.dat" "$TMP/xray/geosite.dat" /usr/local/share/xray/
  XRAY_INSTALLED=1
}

setup_xray_service() {
  local bin
  if [[ -x /usr/local/bin/xray ]]; then bin=/usr/local/bin/xray; else bin="$(command -v xray)"; fi
  install -d -m 755 /usr/local/etc/xray
  install -d -m 750 /var/log/koryvel-xray
  if [[ ! -e /usr/local/etc/xray/config.json ]]; then
    cat > /usr/local/etc/xray/config.json <<'JSON'
{
  "log": {"loglevel": "warning", "access": "/var/log/koryvel-xray/access.log"},
  "stats": {},
  "policy": {
    "levels": {"0": {"statsUserUplink": true, "statsUserDownlink": true}},
    "system": {"statsInboundUplink": true, "statsInboundDownlink": true}
  },
  "api": {"tag": "api", "listen": "127.0.0.1:10085", "services": ["HandlerService", "StatsService"]},
  "inbounds": [],
  "outbounds": [{"protocol": "freedom", "tag": "direct"}, {"protocol": "blackhole", "tag": "block"}],
  "routing": {"rules": [{"type": "field", "inboundTag": ["api"], "outboundTag": "api"}]}
}
JSON
    chmod 600 /usr/local/etc/xray/config.json
  fi
  if ! systemctl cat xray.service >/dev/null 2>&1; then
    cat > /etc/systemd/system/xray.service <<EOF
[Unit]
Description=Xray Service
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
Environment=XRAY_LOCATION_ASSET=/usr/local/share/xray
ExecStart=$bin run -config /usr/local/etc/xray/config.json
Restart=on-failure
RestartSec=3
LimitNOFILE=1048576

[Install]
WantedBy=multi-user.target
EOF
    systemctl daemon-reload
    systemctl enable --now xray.service
  elif [[ "${XRAY_INSTALLED:-0}" == 1 ]]; then
    systemctl enable --now xray.service
  fi
}

write_cli() {
  install -m 755 "$1/koryvel" "$CLI_FILE"
}

main() {
  local port="${KORYVEL_PORT:-}" public_host="${KORYVEL_PUBLIC_HOST:-}" bind="${KORYVEL_BIND:-0.0.0.0}"
  local update=0 existing=0 tag base dest previous="" user pass path fernet public_url xray_bin
  while (( $# )); do
    case "$1" in
      --port) [[ $# -ge 2 ]] || die "--port requires a value"; port="$2"; shift 2 ;;
      --port=*) port="${1#*=}"; shift ;;
      --public-host) [[ $# -ge 2 ]] || die "--public-host requires a value"; public_host="$2"; shift 2 ;;
      --bind) [[ $# -ge 2 ]] || die "--bind requires a value"; bind="$2"; shift 2 ;;
      --update) update=1; shift ;;
      -h|--help) usage; return 0 ;;
      *) die "Unknown option: $1" ;;
    esac
  done

  [[ "$(id -u)" -eq 0 ]] || die "Run this installer as root (for example, with sudo)."
  [[ "$(uname -s)" == Linux ]] || die "Koryvel supports Linux only."
  case "$(uname -m)" in x86_64|amd64) ;; *) die "Koryvel requires Linux x86_64." ;; esac
  [[ -d /run/systemd/system ]] && command -v systemctl >/dev/null 2>&1 || die "systemd is required."
  local glibc
  glibc="$(getconf GNU_LIBC_VERSION 2>/dev/null || true)"
  glibc="${glibc#glibc }"
  [[ "$glibc" =~ ^[0-9]+\.[0-9]+$ ]] || die "A glibc-based Linux distribution with glibc 2.38 or newer is required."
  if (( 10#${glibc%%.*} < 2 )) || { (( 10#${glibc%%.*} == 2 )) && (( 10#${glibc#*.} < 38 )); }; then
    die "glibc 2.38 or newer is required (found $glibc). Use Ubuntu 24.04+, Debian 13+, or equivalent."
  fi
  [[ "$KORYVEL_REPO" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die "Invalid KORYVEL_REPO value."
  if [[ -n "$port" ]]; then valid_port "$port" || die "Invalid port: $port"; port=$((10#$port)); fi
  [[ "$bind" =~ ^[0-9]+.[0-9]+.[0-9]+.[0-9]+$ ]] || die "--bind must be an IPv4 address."
  if [[ -n "$public_host" ]]; then
    [[ "$public_host" =~ ^[A-Za-z0-9][A-Za-z0-9.-]*$ ]] || die "Invalid public host."
  fi

  umask 077
  exec 9>/run/koryvel-install.lock
  if command -v flock >/dev/null 2>&1; then
    flock -n 9 || die "Another Koryvel installation or update is running."
  fi

  printf '\nKoryvel Panel — installer\nOfficial channel: https://t.me/Koryvel\n\n'
  ensure_deps
  TMP="$(mktemp -d /tmp/koryvel-install.XXXXXXXX)"
  trap cleanup EXIT

  if [[ -f "$CONFIG_FILE" ]]; then existing=1; fi
  if (( update )) && (( ! existing )); then die "Koryvel is not installed."; fi
  if (( existing )) && [[ -n "$port" && "$port" != "$(get_conf TP_PORT)" ]]; then
    die "Koryvel is already installed. Change its port from the panel settings."
  fi

  tag="$(latest_tag "$KORYVEL_REPO")"
  base="https://github.com/$KORYVEL_REPO/releases/download/$tag"
  info "Downloading Koryvel $tag."
  fetch -o "$TMP/$ASSET" "$base/$ASSET"
  fetch -o "$TMP/SHA256SUMS.txt" "$base/SHA256SUMS.txt"
  verify_download "$TMP"
  safe_extract "$TMP/$ASSET" "$TMP/release"

  chmod 755 "$TMP/release/koryvel-panel"
  "$TMP/release/koryvel-panel" --version >/dev/null || die "The downloaded binary cannot run on this system."

  install_xray
  if [[ -x /usr/local/bin/xray ]]; then xray_bin=/usr/local/bin/xray; else xray_bin="$(command -v xray)"; fi

  if (( ! existing )); then
    if [[ -n "$port" ]]; then
      if port_in_use "$port"; then die "Port $port is already in use."; fi
    else
      local tries=0
      while :; do
        port=$(( 20000 + $(od -An -N2 -tu2 /dev/urandom | tr -d ' ') % 40000 ))
        if ! port_in_use "$port"; then break; fi
        tries=$((tries+1))
        (( tries < 100 )) || die "Could not find a free port."
      done
    fi
    if [[ -z "$public_host" ]]; then
      public_host="$(fetch --max-time 10 -4 https://api.ipify.org 2>/dev/null || true)"
      if [[ ! "$public_host" =~ ^[0-9]+.[0-9]+.[0-9]+.[0-9]+$ ]]; then
        public_host="$(hostname -I 2>/dev/null | awk '{print $1}' || true)"
      fi
      [[ -n "$public_host" ]] || public_host=127.0.0.1
    fi
    public_url="${KORYVEL_PUBLIC_URL:-http://$public_host:$port}"
    public_url="${public_url%/}"
    [[ "$public_url" =~ ^https?://[A-Za-z0-9.-]+(:[0-9]+)?$ ]] || die "Invalid KORYVEL_PUBLIC_URL."
    path="kv-$(random_hex 10)"
    user="admin_$(random_hex 4)"
    pass="$(random_hex 18)"
    fernet="$(openssl rand -base64 32 | tr '+/' '-_' | tr -d '[:space:]')"

    install -d -m 700 "$CONFIG_DIR" "$DATA_DIR"
    cat > "$CONFIG_FILE" <<EOF
TP_DATA=$DATA_DIR
TP_DB=$DATA_DIR/panel.db
TP_PORT=$port
TP_LISTEN=$bind:$port
KORYVEL_BIND=$bind
TP_BASE_PATH=$path
TP_FERNET_KEY=$fernet
TP_OWNER_USER=$user
TP_OWNER_PASS=$pass
TP_PUBLIC_IP=$public_host
TP_PUBLIC_URL=$public_url
TP_PUBLIC_BASE=$public_url
TP_COOKIE_SECURE=$([[ "$public_url" == https://* ]] && echo 1 || echo 0)
TP_WEB_DIR=$INSTALL_ROOT/current/web
TP_AGENT_DIR=$INSTALL_ROOT/current/agent
TP_DOCS_DIR=$INSTALL_ROOT/current/docs
TP_ENV_FILE=$CONFIG_FILE
TP_XRAY_BIN=$xray_bin
TP_XRAY_CONFIG=/usr/local/etc/xray/config.json
TP_XRAY_LOG=/var/log/koryvel-xray/error.log
TP_XRAY_ACCESS_LOG=/var/log/koryvel-xray/access.log
KORYVEL_EXECUTABLE=$INSTALL_ROOT/current/koryvel-panel
KORYVEL_REPO=$KORYVEL_REPO
EOF
    chmod 600 "$CONFIG_FILE"
    cat > "$CONFIG_DIR/initial-credentials" <<EOF
Username: $user
Initial password: $pass
EOF
    chmod 600 "$CONFIG_DIR/initial-credentials"
  fi

  install -d -m 755 "$INSTALL_ROOT" "$INSTALL_ROOT/releases"
  dest="$INSTALL_ROOT/releases/$tag-$(random_hex 4)"
  mkdir -p "$dest"
  cp -a "$TMP/release/." "$dest/"
  chown -R root:root "$dest"
  find "$dest" -type d -exec chmod 755 {} +
  find "$dest" -type f -exec chmod 644 {} +
  chmod 755 "$dest/koryvel-panel" "$dest/koryvel"
  if [[ -L "$INSTALL_ROOT/current" ]]; then previous="$(readlink -f "$INSTALL_ROOT/current")"; fi

  setup_xray_service

  ln -sfn "$dest" "$INSTALL_ROOT/current.new"
  mv -Tf "$INSTALL_ROOT/current.new" "$INSTALL_ROOT/current"

  cat > "$SERVICE_FILE" <<'EOF'
[Unit]
Description=Koryvel Panel
After=network-online.target xray.service
Wants=network-online.target

[Service]
Type=simple
EnvironmentFile=/etc/koryvel/panel.conf
WorkingDirectory=/var/lib/koryvel
ExecStart=/opt/koryvel/current/koryvel-panel
Restart=on-failure
RestartSec=3
TimeoutStop=20
UMask=0077
NoNewPrivileges=true
PrivateTmp=true
LimitNOFILE=1048576

[Install]
WantedBy=multi-user.target
EOF
  chmod 644 "$SERVICE_FILE"
  cat > /etc/systemd/system/koryvel-agent.service <<'EOF'
[Unit]
Description=Koryvel Local Node Agent
After=network-online.target koryvel.service xray.service
Wants=koryvel.service
PartOf=koryvel.service

[Service]
Type=simple
EnvironmentFile=/etc/koryvel/panel.conf
WorkingDirectory=/var/lib/koryvel
ExecStart=/opt/koryvel/current/koryvel-panel --local-agent
Restart=always
RestartSec=5
UMask=0077
NoNewPrivileges=true
PrivateTmp=true
LimitNOFILE=1048576

[Install]
WantedBy=multi-user.target
EOF
  chmod 644 /etc/systemd/system/koryvel-agent.service

  write_cli "$dest"
  systemctl daemon-reload
  systemctl enable koryvel.service >/dev/null 2>&1
  systemctl restart koryvel.service

  port="$(get_conf TP_PORT)"
  path="$(get_conf TP_BASE_PATH)"
  bind="$(get_conf KORYVEL_BIND)"
  local check_host="$bind" ready=0 i
  [[ "$check_host" == 0.0.0.0 || -z "$check_host" ]] && check_host=127.0.0.1
  for i in $(seq 1 45); do
    if curl --noproxy '*' -fsS --max-time 2 -o /dev/null "http://$check_host:$port/$path/" 2>/dev/null; then
      ready=1; break
    fi
    sleep 1
  done

  if (( ! ready )); then
    if [[ -n "$previous" && -d "$previous" ]]; then
      info "The new version did not start; restoring the previous version."
      ln -sfn "$previous" "$INSTALL_ROOT/current.new"
      mv -Tf "$INSTALL_ROOT/current.new" "$INSTALL_ROOT/current"
      write_cli "$previous"
      systemctl restart koryvel.service
    fi
    die "Koryvel did not become ready. Check: journalctl -u koryvel.service"
  fi

  systemctl enable koryvel-agent.service >/dev/null 2>&1
  systemctl restart koryvel-agent.service

  # The administrator password is stored as a hash in the database after first start.
  sed -i '/^TP_OWNER_PASS=/d' "$CONFIG_FILE"

  # Keep only the active release.
  local old
  for old in "$INSTALL_ROOT"/releases/*; do
    [[ -d "$old" && "$old" != "$dest" ]] || continue
    rm -rf -- "$old"
  done

  info "Koryvel $tag is running."
  "$CLI_FILE" info
  printf '\nIf a firewall is enabled, allow TCP port %s. Use an HTTPS reverse proxy for production access.\n' "$port"
}

main "$@"
