#!/usr/bin/env bash
# meu-console.sh — transforma uma Bazzite limpa num console de games + central
# multimídia operável pelo controle. Família meu-* (open source, forkável).
#
# Fundação (base CLI, rede/SSH só-LAN + mDNS, motor de IA, receita) + fase
# console (hub no Game Mode, mídia/Kodi, perfil infantil, streaming, emulação,
# loja de apps e executor de IA). Alvo: imagem bazzite-deck-nvidia.
#
# Regras da casa: arquivo único, idempotente, sem segredos, prompt-driven
# (Enter = default, ≤3 opções), backups *.bak-<timestamp>, nunca força reboot.
#
# Uso: ./meu-console.sh [--help]
#   MEU_CONSOLE_INTERACTIVE=0  roda sem perguntar (usa os defaults)

# ---------------------------------------------------------------------------
# Personalize aqui (forkers: editem à vontade)
# ---------------------------------------------------------------------------

# Programas da base CLI (perfil "server" do meu-terminal: só ferramentas, sem
# camada visual). Nomes do Homebrew; o mapa abaixo traduz p/ dnf (distrobox).
BASE_CLI_PKGS=(git jq fd ripgrep bat tmux neovim node)
declare -gA DNF_NAME=([fd]=fd-find [node]=nodejs)

DISTROBOX_NAME="meu-console-cli"
DISTROBOX_IMAGE="registry.fedoraproject.org/fedora-toolbox:latest"

AI_HARNESS_PKG="command-code"   # npm i -g command-code  → binário "cmd"

# Catálogo de streaming (forkers editam à vontade). Ordem = ordem no wizard.
# Cada serviço vira um atalho não-Steam: os com URL abrem como PWA (navegador
# --app, 1080p/L3); "stremio" é app nativo (Flatpak), por isso sem URL.
STREAMING_SERVICES=(netflix disneyplus max primevideo globoplay clarotvplus \
  appletvplus paramountplus plutotv crunchyroll youtube stremio)
declare -gA STREAMING_URL=(
  [netflix]="https://www.netflix.com"
  [disneyplus]="https://www.disneyplus.com"
  [max]="https://play.max.com"
  [primevideo]="https://www.primevideo.com"
  [globoplay]="https://globoplay.globo.com"
  [clarotvplus]="https://www.clarotvmais.com.br"
  [appletvplus]="https://tv.apple.com"
  [paramountplus]="https://www.paramountplus.com"
  [plutotv]="https://pluto.tv"
  [crunchyroll]="https://www.crunchyroll.com"
  [youtube]="https://www.youtube.com"
)
declare -gA STREAMING_LABEL=(
  [netflix]="Netflix" [disneyplus]="Disney+" [max]="Max"
  [primevideo]="Prime Video" [globoplay]="Globoplay" [clarotvplus]="Claro tv+"
  [appletvplus]="Apple TV+" [paramountplus]="Paramount+" [plutotv]="Pluto TV"
  [crunchyroll]="Crunchyroll" [youtube]="YouTube" [stremio]="Stremio"
)
# Flatpak app id dos serviços com cliente nativo (sem PWA).
declare -gA STREAMING_FLATPAK=([stremio]="com.stremio.Stremio")

# Catálogo da loja de apps (opt-in; default = desligado; forkers editam).
STORE_APPS=(com.brave.Browser com.spotify.Client com.discordapp.Discord)
declare -gA STORE_LABEL=(
  [com.brave.Browser]="Brave (browser)"
  [com.spotify.Client]="Spotify"
  [com.discordapp.Discord]="Discord"
)

# ---------------------------------------------------------------------------
# Caminhos (tudo fora do repo)
# ---------------------------------------------------------------------------
MC_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/meu-console"
MC_STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/meu-console"
MC_DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/meu-console"
# Prefixo p/ arquivos de sistema (testes apontam p/ um diretório temporário).
MEU_CONSOLE_ROOT="${MEU_CONSOLE_ROOT:-}"
BREW_BIN="${BREW_BIN:-/home/linuxbrew/.linuxbrew/bin/brew}"

# ---------------------------------------------------------------------------
# Logging
# ---------------------------------------------------------------------------
log_info()  { printf '\033[1;34m[meu-console]\033[0m %s\n' "$*" >&2; }
log_ok()    { printf '\033[1;32m[meu-console] ✓\033[0m %s\n' "$*" >&2; }
log_warn()  { printf '\033[1;33m[meu-console] !\033[0m %s\n' "$*" >&2; }
log_error() { printf '\033[1;31m[meu-console] ✗\033[0m %s\n' "$*" >&2; }
section()   { printf '\n\033[1m== %s ==\033[0m\n' "$*" >&2; }

# Pendências mostradas no relatório final.
PENDING=()
pending() { PENDING+=("$*"); }

# ---------------------------------------------------------------------------
# Motor de perguntas
# ---------------------------------------------------------------------------
if [[ -n "${MEU_CONSOLE_INTERACTIVE:-}" ]]; then
  INTERACTIVE="$MEU_CONSOLE_INTERACTIVE"
elif [[ -t 0 ]]; then
  INTERACTIVE=1
else
  INTERACTIVE=0
fi

# ask_yes_no "pergunta" s|n  → rc 0 = sim, 1 = não
ask_yes_no() {
  local prompt="$1" def="${2:-y}" ans hint="[Y/n]"
  [[ "$def" == n ]] && hint="[y/N]"
  if [[ "$INTERACTIVE" == 1 ]]; then
    printf '%s %s ' "$prompt" "$hint" >&2
    read -r ans || ans=""
  fi
  ans="${ans:-$def}"
  case "${ans,,}" in
    s|sim|y|yes) return 0 ;;
    *) return 1 ;;
  esac
}

# ask_choice "pergunta" <índice-default> op1 [op2 [op3]]  → imprime a opção
ask_choice() {
  local prompt="$1" def="$2"; shift 2
  local opts=("$@") i ans
  if (( ${#opts[@]} < 1 || ${#opts[@]} > 3 )); then
    log_error "ask_choice: expected 1 to 3 choices (received ${#opts[@]})"
    return 2
  fi
  if [[ "$INTERACTIVE" == 1 ]]; then
    printf '%s\n' "$prompt" >&2
    for i in "${!opts[@]}"; do
      local mark=" "; (( i + 1 == def )) && mark="*"
      printf '  %s %d) %s\n' "$mark" "$((i + 1))" "${opts[i]}" >&2
    done
    printf 'Choice [%d]: ' "$def" >&2
    read -r ans || ans=""
  fi
  ans="${ans:-$def}"
  if ! [[ "$ans" =~ ^[0-9]+$ ]] || (( ans < 1 || ans > ${#opts[@]} )); then
    log_warn "Invalid choice '$ans'. Using default ($def)."
    ans="$def"
  fi
  printf '%s\n' "${opts[ans - 1]}"
}

# ask_text "pergunta" "default"  → imprime a resposta
ask_text() {
  local prompt="$1" def="${2:-}" ans=""
  if [[ "$INTERACTIVE" == 1 ]]; then
    if [[ -n "$def" ]]; then printf '%s [%s]: ' "$prompt" "$def" >&2
    else printf '%s: ' "$prompt" >&2; fi
    read -r ans || ans=""
  fi
  printf '%s\n' "${ans:-$def}"
}

# ---------------------------------------------------------------------------
# Utilitários
# ---------------------------------------------------------------------------
have() { command -v "$1" >/dev/null 2>&1; }
# Nome curto: o Avahi publica só até o 1º ponto (<nome>.local).
host_name() { local n; n="$(uname -n)"; printf '%s\n' "${n%%.*}"; }

as_root() {
  if [[ "$EUID" -eq 0 ]]; then "$@"; else sudo "$@"; fi
}

timestamp() { date +%Y%m%d-%H%M%S; }

# backup_file caminho — copia p/ caminho.bak-<timestamp> se existir.
backup_file() {
  local f="$1" b
  [[ -e "$f" ]] || return 0
  b="$f.bak-$(timestamp)"
  [[ -e "$b" ]] && b="$b-$$"
  cp -a -- "$f" "$b"
}

# write_if_changed caminho [root] < conteúdo — só escreve se mudou (com backup).
# Com "root", escreve via as_root (arquivos de sistema).
write_if_changed() {
  local f="$1" mode="${2:-}" tmp result=0 dir
  tmp="$(mktemp)" || return 1
  if ! cat > "$tmp"; then
    rm -f -- "$tmp"
    return 1
  fi
  if [[ -f "$f" ]] && cmp -s "$tmp" "$f"; then
    rm -f -- "$tmp"
    return
  fi

  dir="$(dirname "$f")"
  if [[ "$mode" == root ]]; then
    if [[ -e "$f" ]]; then
      as_root cp -a -- "$f" "$f.bak-$(timestamp)" || result=$?
    fi
    if (( result == 0 )); then
      as_root mkdir -p "$dir" && as_root cp -- "$tmp" "$f" || result=$?
    fi
  else
    backup_file "$f" && mkdir -p "$dir" && cp -- "$tmp" "$f" || result=$?
  fi
  rm -f -- "$tmp"
  return "$result"
}

# ---------------------------------------------------------------------------
# Guarda-Bazzite
# ---------------------------------------------------------------------------
os_release_field() {
  local key="$1" file="${OS_RELEASE:-/etc/os-release}" line
  [[ -r "$file" ]] || return 1
  line="$(grep -E "^${key}=" "$file" | tail -n1)" || return 1
  line="${line#*=}"; line="${line%\"}"; line="${line#\"}"
  printf '%s\n' "$line"
}

is_bazzite() { [[ "$(os_release_field ID)" == bazzite ]]; }
is_nvidia_image() { [[ "$(os_release_field VARIANT_ID)" == *nvidia* ]]; }

require_bazzite_or_refuse() {
  if ! is_bazzite; then
    log_error "This script requires Bazzite (https://bazzite.gg)."
    log_error "Detected system: $(os_release_field PRETTY_NAME || echo unknown)."
    exit 2
  fi
}

# ---------------------------------------------------------------------------
# Receita (chave=valor; nunca segredos; lida sem executar código)
# ---------------------------------------------------------------------------
declare -gA RECIPE=()
RECIPE_KEYS=()
RECIPE_PATH=""

recipe_init() {
  RECIPE_PATH="${1:-$MC_CONFIG_DIR/receita.conf}"
  RECIPE=(); RECIPE_KEYS=()
  [[ -f "$RECIPE_PATH" ]] || return 0
  local line k v
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" || "$line" == \#* || "$line" != *=* ]] && continue
    k="${line%%=*}"; v="${line#*=}"
    [[ "$k" =~ ^[a-z0-9_]+$ ]] || continue
    [[ -v "RECIPE[$k]" ]] || RECIPE_KEYS+=("$k")
    RECIPE[$k]="$v"
  done < "$RECIPE_PATH"
}

recipe_is_secret_key() { [[ "$1" =~ _(key|token|password|secret|pass)$ ]]; }

recipe_set() {
  local k="$1" v="$2"
  if ! [[ "$k" =~ ^[a-z0-9_]+$ ]]; then log_error "Recipe: invalid key '$k'"; return 1; fi
  if recipe_is_secret_key "$k"; then
    log_error "Recipe: sensitive key '$k' is prohibited"; return 1
  fi
  if [[ "$v" == *$'\n'* ]]; then log_error "Recipe: multiline value for '$k'"; return 1; fi
  [[ -v "RECIPE[$k]" ]] || RECIPE_KEYS+=("$k")
  RECIPE[$k]="$v"
}

recipe_get() { [[ -v "RECIPE[$1]" ]] && printf '%s\n' "${RECIPE[$1]}"; }

recipe_write() {
  [[ -n "$RECIPE_PATH" ]] || { log_error "Initialize the recipe before writing it"; return 1; }
  local k
  {
    echo "# Recipe generated by meu-console."
    echo "# Run ./meu-console.sh again to update your choices."
    echo "# Store credentials separately in secrets.env (mode 600)."
    for k in "${RECIPE_KEYS[@]}"; do printf '%s=%s\n' "$k" "${RECIPE[$k]}"; done
  } | write_if_changed "$RECIPE_PATH"
}

# ---------------------------------------------------------------------------
# Etapa 1 — Base CLI
# ---------------------------------------------------------------------------
find_brew() {
  if have brew; then command -v brew
  elif [[ -x "$BREW_BIN" ]]; then printf '%s\n' "$BREW_BIN"
  else return 1; fi
}

install_base_cli() {
  section "Command-line tools"
  local def=1 method
  [[ "$(recipe_get cli_method)" == distrobox ]] && def=2
  method="$(ask_choice "How should command-line tools be installed?" "$def" \
    "brew (recommended on Bazzite)" "distrobox (isolated Fedora container)")"
  method="${method%% *}"
  recipe_set cli_method "$method"

  if [[ "$method" == brew ]]; then
    local brew; brew="$(find_brew)" || {
      log_error "Homebrew is unavailable. Complete Bazzite's Homebrew setup and try again."
      return 1
    }
    local installed missing=() p
    installed=" $("$brew" list --formula -1 2>/dev/null | tr '\n' ' ') "
    for p in "${BASE_CLI_PKGS[@]}"; do
      [[ "$installed" == *" $p "* ]] || missing+=("$p")
    done
    if (( ${#missing[@]} == 0 )); then log_ok "Command-line tools are already installed."; return 0; fi
    log_info "Installing with Homebrew: ${missing[*]}"
    "$brew" install "${missing[@]}"
  else
    have distrobox || { log_error "Distrobox is unavailable."; return 1; }
    if ! distrobox list 2>/dev/null | awk -F'|' '{gsub(/ /,"",$2); print $2}' | grep -qx "$DISTROBOX_NAME"; then
      log_info "Creating container $DISTROBOX_NAME"
      distrobox create --yes --name "$DISTROBOX_NAME" --image "$DISTROBOX_IMAGE"
    fi
    local pkgs=() p
    for p in "${BASE_CLI_PKGS[@]}"; do pkgs+=("${DNF_NAME[$p]:-$p}"); done
    log_info "Installing in the container: ${pkgs[*]}"
    distrobox enter "$DISTROBOX_NAME" -- sudo dnf install -y "${pkgs[@]}"
    pending "Access the installed tools with 'distrobox enter $DISTROBOX_NAME'."
  fi
  log_ok "Command-line tools are ready."
}

configure_git_identity() {
  have git || return 0
  local name email
  name="$(git config --global user.name || true)"
  email="$(git config --global user.email || true)"
  name="$(ask_text "Your Git display name" "$name")"
  email="$(ask_text "Your Git email address" "$email")"
  if [[ -z "$name" || -z "$email" ]]; then
    log_warn "The Git name or email is missing."
    pending "Set the Git identity with git config --global user.name and user.email."
    return 0
  fi
  [[ "$(git config --global user.name || true)" == "$name" ]] || git config --global user.name "$name"
  [[ "$(git config --global user.email || true)" == "$email" ]] || git config --global user.email "$email"
  log_ok "git: $name <$email>"
}

# ---------------------------------------------------------------------------
# Etapa 2 — Rede (prioridade/failover) + SSH só-LAN + mDNS
# ---------------------------------------------------------------------------

# Imprime "dispositivo tipo estado" de cabos e Wi-Fi (cabos primeiro).
detect_interfaces() {
  local out
  out="$(nmcli -t -f DEVICE,TYPE,STATE device status 2>/dev/null)" || return 1
  awk -F: '$2=="ethernet"{print $1, $2, $3}' <<<"$out"
  awk -F: '$2=="wifi"{print $1, $2, $3}' <<<"$out"
}

# set_connection_priority dev1 [dev2 ...] — o 1º é o preferido.
set_connection_priority() {
  local i=0 dev con prio metric cur
  for dev in "$@"; do
    prio=$((100 - 10 * i)); metric=$((100 * (i + 1))); i=$((i + 1))
    con="$(nmcli -g GENERAL.CONNECTION device show "$dev" 2>/dev/null)"
    if [[ -z "$con" ]]; then log_warn "$dev has no active connection. Skipping."; continue; fi
    cur="$(nmcli -g connection.autoconnect-priority,ipv4.route-metric connection show "$con" 2>/dev/null | tr '\n' ' ')"
    if [[ "$cur" == "$prio $metric " ]]; then
      log_ok "$dev ($con): priority $prio / metric $metric already set"; continue
    fi
    as_root nmcli connection modify "$con" connection.autoconnect-priority "$prio" \
      ipv4.route-metric "$metric" ipv6.route-metric "$metric"
    log_ok "$dev ($con): priority $prio / metric $metric"
  done
}

configure_network() {
  section "Network priority and failover"
  local devs=() eth=() wifi=() d t _
  while read -r d t _; do
    [[ -z "$d" ]] && continue
    devs+=("$d"); [[ "$t" == ethernet ]] && eth+=("$d") || wifi+=("$d")
  done < <(detect_interfaces)
  if (( ${#devs[@]} == 0 )); then log_warn "No managed network interfaces were found."; return 0; fi
  log_info "interfaces: ${devs[*]}"
  local choice order=()
  choice="$(ask_choice "Which network connection should take priority?" 1 \
    "Ethernet first, Wi-Fi as backup" "Wi-Fi first" "Keep current settings")"
  case "$choice" in
    Ethernet*)  order=("${eth[@]}" "${wifi[@]}") ;;
    Wi-Fi*) order=("${wifi[@]}" "${eth[@]}") ;;
    *) recipe_set net_priority none; log_info "Keeping existing network settings."; return 0 ;;
  esac
  recipe_set net_priority "${order[*]}"
  set_connection_priority "${order[@]}"
}

# Dispositivo da rota padrão.
default_dev() { ip -4 route show default 2>/dev/null | awk '{for(i=1;i<NF;i++) if($i=="dev"){print $(i+1); exit}}'; }

# Sub-rede da LAN (ex.: 192.168.1.0/24) do dispositivo da rota padrão.
lan_subnet() {
  local dev; dev="$(default_dev)"; [[ -n "$dev" ]] || return 1
  ip -4 route show dev "$dev" proto kernel scope link 2>/dev/null | awk 'NR==1{print $1}'
}

is_private_net() {
  [[ "$1" =~ ^10\. || "$1" =~ ^192\.168\. || "$1" =~ ^172\.(1[6-9]|2[0-9]|3[01])\. ]]
}

enable_ssh_lan() {
  section "SSH on the local network"
  local net zone rule auth changed=0
  net="$(lan_subnet)" || return 1
  if [[ -z "$net" ]] || ! is_private_net "$net"; then
    log_error "Subnet '${net:-?}' is outside private IPv4 ranges. SSH setup skipped."
    return 1
  fi
  recipe_set ssh_lan_subnet "$net"

  zone="$(firewall-cmd --get-default-zone 2>/dev/null)" || return 1
  [[ -n "$zone" ]] || return 1
  rule="rule family=\"ipv4\" source address=\"$net\" service name=\"ssh\" accept"
  if firewall-cmd --permanent --zone="$zone" --query-service=ssh >/dev/null 2>&1; then
    log_info "Restricting SSH in zone $zone to the local subnet."
    as_root firewall-cmd --permanent --zone="$zone" --remove-service=ssh || return 1
    changed=1
  fi
  if firewall-cmd --permanent --zone="$zone" --query-rich-rule="$rule" >/dev/null 2>&1; then
    log_ok "Firewall: SSH rule for $net already exists."
  else
    as_root firewall-cmd --permanent --zone="$zone" --add-rich-rule="$rule" || return 1
    changed=1
  fi
  if (( changed )); then
    as_root firewall-cmd --reload || return 1
    log_ok "Firewall: applied the local SSH rule for $net in zone $zone."
  fi

  auth="$(ask_choice "Which SSH authentication method should be used?" 1 \
    "Key only (disables password login once a key is present)" "Key or password")"
  local dropin="$MEU_CONSOLE_ROOT/etc/ssh/sshd_config.d/50-meu-console.conf"
  if [[ "$auth" == "Key only"* ]]; then
    recipe_set ssh_auth key
    if [[ -s "$HOME/.ssh/authorized_keys" ]]; then
      printf '# Generated by meu-console\nPasswordAuthentication no\nKbdInteractiveAuthentication no\n' \
        | write_if_changed "$dropin" root || return 1
      if systemctl is-active --quiet sshd; then
        as_root systemctl reload sshd || return 1
      fi
      log_ok "SSH key authentication selected."
    else
      log_warn "No key was found in ~/.ssh/authorized_keys. Password login settings are unchanged."
      pending "Copy your key with ssh-copy-id $(id -un)@$(host_name).local and rerun setup to disable password login."
    fi
  else
    recipe_set ssh_auth key+password
    if [[ -e "$dropin" ]]; then
      as_root mv -- "$dropin" "$dropin.bak-$(timestamp)"
      as_root systemctl reload sshd 2>/dev/null || true
    fi
    log_ok "SSH key or password authentication selected."
  fi

  if systemctl is-active --quiet sshd; then
    log_ok "sshd is already active."
  else
    as_root systemctl enable --now sshd || return 1
    log_ok "sshd enabled."
  fi
}

enable_mdns() {
  local zone
  if systemctl is-active --quiet avahi-daemon; then log_ok "Avahi (mDNS) is already active."
  else as_root systemctl enable --now avahi-daemon; log_ok "Avahi (mDNS) enabled."; fi
  zone="$(firewall-cmd --get-default-zone 2>/dev/null)"
  if ! firewall-cmd --permanent --zone="$zone" --query-service=mdns >/dev/null 2>&1; then
    as_root firewall-cmd --permanent --zone="$zone" --add-service=mdns
    as_root firewall-cmd --reload
  fi
  log_ok "Local hostname: $(host_name).local"
}

show_ip_mac() {
  local dev ipaddr mac
  dev="$(default_dev)"
  if [[ -z "$dev" ]]; then echo "No default IPv4 route was found."; return 0; fi
  ipaddr="$(ip -4 -o addr show dev "$dev" 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n1)"
  mac="$(ip link show dev "$dev" 2>/dev/null | awk '/link\/ether/{print $2}')"
  printf '  Host:  %s.local\n' "$(host_name)"
  printf '  IP:    %s   (interface %s, via DHCP)\n' "${ipaddr:-?}" "$dev"
  printf '  MAC:   %s   (optional router DHCP reservation)\n' "${mac:-?}"
}

# ---------------------------------------------------------------------------
# Etapa 3 — AI assistant (Command Code, pluggable; chave fora do repo)
# ---------------------------------------------------------------------------
install_ai_harness() {
  section "AI assistant"
  local choice
  choice="$(ask_choice "Install an AI assistant for apps outside the catalog?" 2 \
    "Command Code" "Skip for now")"
  if [[ "$choice" == Skip* ]]; then recipe_set ai_harness none; log_info "Skipping the AI assistant."; return 0; fi
  recipe_set ai_harness command-code
  if have cmd && cmd --version >/dev/null 2>&1; then log_ok "Command Code is already installed."; return 0; fi
  have npm || { log_error "npm is unavailable. Install Node.js on the host first."; return 1; }
  log_info "Installing Command Code (npm i -g $AI_HARNESS_PKG)"
  npm i -g "$AI_HARNESS_PKG@latest"
  log_ok "Command Code installed as 'cmd'."
}

configure_ai_provider() {
  [[ "$(recipe_get ai_harness)" == none ]] && return 0
  local choice
  choice="$(ask_choice "How should the AI assistant authenticate?" 1 \
    "Command Code account (cmd login in a browser)" "API key (stored in secrets.env)" "Configure later")"
  case "$choice" in
    Command*) recipe_set ai_auth login
            pending "Sign in to the AI assistant with cmd login." ;;
    API*) recipe_set ai_auth api-key
            store_ai_key ;;
    *)      recipe_set ai_auth later
            pending "Configure the AI assistant later with cmd login." ;;
  esac
}

# Lê a chave (oculta) e grava em secrets.env (chmod 600). Nunca na receita.
store_ai_key() {
  local key="" f="$MC_CONFIG_DIR/secrets.env"
  if [[ -t 0 ]]; then printf 'Enter the API key (hidden): ' >&2; read -rs key; echo >&2
  else read -r key || true; fi
  if [[ -z "$key" ]]; then log_warn "No key entered. Configure it later."; return 0; fi
  ( umask 077
    mkdir -p "$MC_CONFIG_DIR"
    printf '# meu-console credentials. Keep this file out of version control.\nCOMMAND_CODE_API_KEY=%q\n' "$key" > "$f" )
  chmod 600 "$f"
  log_ok "API key saved in $f (chmod 600)"
}

write_ai_guardrail() {
  local g="$MC_CONFIG_DIR/ai-guardrail.md"
  mkdir -p "$MC_CONFIG_DIR" "$MC_STATE_DIR"
  write_if_changed "$g" <<EOF
# AI approval policy for meu-console

Read the recipe at $MC_CONFIG_DIR/receita.conf. Explain each sensitive
action and get explicit confirmation before package, service, network,
firewall, or boot changes. Confirm every sudo, pkexec, or rpm-ostree command individually.
Log approved actions and outcomes in $MC_STATE_DIR/ai-actions.log without credentials. Respect licenses
and subscriptions. Do not use pirated content. Keep SSH on the LAN and leave reboots to the user.
EOF
  log_ok "AI approval policy saved in $g"
}

validate_ai() {
  [[ "$(recipe_get ai_harness)" == command-code ]] || return 0
  local f="$MC_CONFIG_DIR/secrets.env" out
  # shellcheck source=/dev/null
  if out="$( set -a; [[ -r "$f" ]] && source "$f"; set +a
             timeout 90 cmd -p "Reply with only: ok" --max-turns 1 </dev/null 2>&1 )"; then
    log_ok "AI assistant replied: ${out:0:60}"
  else
    log_warn "The AI assistant did not respond. Check your sign-in with cmd login."
  fi
  return 0
}

# ---------------------------------------------------------------------------
# Fase console — hub (atalhos não-Steam + collections, reproduzíveis)
# ---------------------------------------------------------------------------
# A fonte da verdade é um manifesto declarativo (reconstrói o hub sem cliques).
# A injeção real no Steam é best-effort quando a ferramenta existe (máquina real).
_slug() { local s="${1,,}"; s="${s// /-}"; printf '%s\n' "${s//[^a-z0-9._-]/}"; }

app_launcher_dir() { printf '%s\n' "$MC_DATA_DIR/launchers"; }

# make_app_launcher "Nome" "https://url" → gera o script --app (navegador numa
# janela dedicada) e imprime o caminho. Idempotente.
make_app_launcher() {
  local nome="$1" url="$2" dir f
  dir="$(app_launcher_dir)"; mkdir -p "$dir"
  f="$dir/$(_slug "$nome").sh"
  write_if_changed "$f" <<EOF
#!/usr/bin/env bash
# Browser launcher for "$nome", generated by meu-console.
for b in brave-browser chromium chromium-browser google-chrome-stable; do
  command -v "\$b" >/dev/null 2>&1 && exec "\$b" --app=$url "\$@"
done
command -v flatpak >/dev/null 2>&1 && exec flatpak run com.brave.Browser --app=$url "\$@"
exec xdg-open $url
EOF
  chmod +x "$f"
  printf '%s\n' "$f"
}

# ensure_collection "Nome" — registra a collection (idempotente).
ensure_collection() {
  local nome="$1" f="$MC_STATE_DIR/collections.list"
  mkdir -p "$MC_STATE_DIR"; touch "$f"
  grep -qxF "$nome" "$f" || printf '%s\n' "$nome" >> "$f"
}

# add_nonsteam_shortcut "Nome" "exec" ["Collection"] — registra no manifesto
# (fonte da verdade) sem duplicar; injeta no Steam se a ferramenta existir.
add_nonsteam_shortcut() {
  local nome="$1" exec_cmd="$2" coll="${3:-}" f="$MC_STATE_DIR/shortcuts.tsv" fresh=0
  local path_pattern='^/[-a-zA-Z0-9_./ ]+$' desktop
  if [[ "$exec_cmd" == *.sh && "$exec_cmd" =~ $path_pattern && -x "$exec_cmd" ]]; then
    desktop="${exec_cmd%.sh}.desktop"
    printf '[Desktop Entry]\nType=Application\nName=%s\nExec="%s"\nTerminal=false\n' \
      "$nome" "$exec_cmd" | write_if_changed "$desktop" || return 1
    exec_cmd="$desktop"
  fi
  mkdir -p "$MC_STATE_DIR"; touch "$f"
  if ! awk -F'\t' -v n="$nome" -v path="$exec_cmd" -v collection="$coll" \
    '$1 == n && $2 == path && $3 == collection { found = 1 } END { exit !found }' "$f"; then
    {
      awk -F'\t' -v n="$nome" '$1 != n' "$f"
      printf '%s\t%s\t%s\n' "$nome" "$exec_cmd" "$coll"
    } | write_if_changed "$f" || return 1
    fresh=1
  fi
  [[ -n "$coll" ]] && ensure_collection "$coll"
  # The Bazzite helper opens Steam and accepts a file path, not a shell command.
  if (( fresh )) && [[ "$INTERACTIVE" == 1 && -z "${SSH_CONNECTION:-}" &&
                         -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" &&
                         "$exec_cmd" =~ $path_pattern && -f "$exec_cmd" ]] &&
     have steamos-add-to-steam && steamos-add-to-steam "$exec_cmd" >/dev/null 2>&1; then
    return 0
  fi
  pending "Check Steam for $nome. If it is missing, add $exec_cmd in Desktop Mode."
}


add_flatpak_shortcut() {
  local name="$1" id="$2" collection="$3" dir launcher
  [[ "$id" =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]*$ ]] || return 1
  dir="$(app_launcher_dir)"
  mkdir -p "$dir"
  launcher="$dir/$id.sh"
  {
    printf '#!/usr/bin/env bash\n'
    printf 'exec flatpak run %q "$@"\n' "$id"
  } | write_if_changed "$launcher" || return 1
  chmod +x "$launcher" || return 1
  add_nonsteam_shortcut "$name" "$launcher" "$collection"
}

# ---------------------------------------------------------------------------
# Fase console — mídia (Kodi: biblioteca local offline estilo streaming)
# ---------------------------------------------------------------------------
# Instala um app Flatpak só se faltar (idempotente). Só aponta acervo do usuário.
flatpak_install() {
  local id="$1"
  if flatpak list --app --columns=application 2>/dev/null | grep -qx "$id"; then
    return 0
  fi
  flatpak install -y flathub "$id"
}

# Diretório de userdata do Kodi (Flatpak). Override por KODI_USERDATA (teste/forker).
kodi_userdata_dir() {
  printf '%s\n' "${KODI_USERDATA:-$HOME/.var/app/org.xbmc.Kodi/.kodi/userdata}"
}

install_media_center() {
  section "Media center"
  local mc; mc="$(recipe_get media_center || true)"
  if [[ "$mc" == kodi ]]; then
    if flatpak_install org.xbmc.Kodi; then
      log_ok "Kodi Flatpak is available."
      add_flatpak_shortcut "Kodi" "org.xbmc.Kodi" "Media"
    else
      pending "Kodi Flatpak installation failed. Install it before adding a Steam shortcut."
    fi
  else
    log_info "Media center: skipped (media_center=${mc:-unset})."
  fi
  # Stremio tem cliente nativo no Linux → app, não PWA.
  if [[ ",$(recipe_get streaming_services)," == *,stremio,* ]]; then
    flatpak_install com.stremio.Stremio && \
      add_flatpak_shortcut "Stremio" "com.stremio.Stremio" "Streaming"
  fi
}

# Start a new Kodi sources file without replacing an existing library.
kodi_create_sources() {
  local file="$1" name="$2" path="$3"
  path=${path%/}/
  path=${path//&/\&amp;}
  path=${path//</\&lt;}
  path=${path//>/\&gt;}

  if [[ -e "$file" || -L "$file" ]]; then
    pending "Kodi: manage '$name' in Kodi. Existing sources were preserved."
    return 0
  fi

  ( set -o noclobber; cat > "$file" ) <<EOF
<sources>
  <video>
    <source>
      <name>$name</name>
      <path pathversion="1">$path</path>
      <allowsharing>true</allowsharing>
    </source>
  </video>
</sources>
EOF
}

kodi_local_library() {
  local path="$1" ud
  ud="$(kodi_userdata_dir)"
  mkdir -p "$ud"
  kodi_create_sources "$ud/sources.xml" "My Library" "$path" || return
  pending "Kodi: open Videos > Files, choose the source, and select Set content to enable metadata scraping."
  log_info "Requested Kodi video source: $path"
}

# ---------------------------------------------------------------------------
# Fase console — emulação (EmuDeck + ROMs no SSD; SEM pirataria)
# ---------------------------------------------------------------------------
# Sugere o maior ponto de montagem extra (ex.: o SSD de 480 GB) p/ as ROMs.
detect_roms_mount() {
  local m
  m="$(df -P 2>/dev/null \
        | awk 'NR>1 && $6 ~ /^\/(mnt|run\/media|media)\// {print $4, $6}' \
        | sort -rn | head -1 | awk '{print $2}')"
  printf '%s\n' "${m:-/mnt/roms}"
}

# Encaminha o EmuDeck (só aponta o acervo do usuário; nada é baixado).
install_emulation() {
  section "Emulation"
  local fe roms; fe="$(recipe_get emulation_frontend || true)"; roms="$(recipe_get roms_path || true)"
  if [[ "$fe" != emudeck ]]; then
    log_info "Set up the '${fe:-none}' emulation frontend manually."
    return 0
  fi
  if ! ask_yes_no "Run EmuDeck setup now?" s; then
    pending "Emulation: run 'ujust setup-emudeck' when ready."
    return 0
  fi
  if have ujust; then
    ujust setup-emudeck || pending "EmuDeck setup failed. Complete it manually."
  else
    pending "ujust is unavailable. Use the official EmuDeck installer at emudeck.com."
  fi
  [[ -n "$roms" ]] && pending "EmuDeck: point the ROM library to '$roms'. Provide your own legally obtained ROMs and BIOS files."
  log_ok "See the EmuDeck setup notes in the report."
}

# ---------------------------------------------------------------------------
# Fase console — streaming (12 serviços; PWA ou app nativo → collection)
# ---------------------------------------------------------------------------
setup_streaming() {
  section "Streaming"
  local csv; csv="$(recipe_get streaming_services || true)"
  [[ -n "$csv" ]] || { log_info "No streaming services selected."; return 0; }
  local svcs svc label launcher need_browser=0
  IFS=',' read -ra svcs <<< "$csv"
  for svc in "${svcs[@]}"; do
    [[ -n "$svc" ]] || continue
    label="${STREAMING_LABEL[$svc]:-$svc}"
    if [[ -n "${STREAMING_FLATPAK[$svc]:-}" ]]; then
      flatpak_install "${STREAMING_FLATPAK[$svc]}" && \
        add_flatpak_shortcut "$label" "${STREAMING_FLATPAK[$svc]}" "Streaming"
    elif [[ -n "${STREAMING_URL[$svc]:-}" ]]; then
      launcher="$(make_app_launcher "$label" "${STREAMING_URL[$svc]}")"
      add_nonsteam_shortcut "$label" "$launcher" "Streaming"
      need_browser=1
    else
      log_warn "Skipping '$svc'. It has no URL or application in the catalog."
    fi
  done
  (( need_browser )) && pending "Streaming: install a compatible browser and verify playback resolution and controller navigation for each service."
  log_ok "Streaming selections processed: ${#svcs[@]}"
}

# ---------------------------------------------------------------------------
# Fase console — loja de apps (catálogo opt-in; o resto vai pra IA)
# ---------------------------------------------------------------------------
install_store_apps() {
  section "App catalog"
  local csv; csv="$(recipe_get store_apps || true)"
  [[ -n "$csv" ]] || { log_info "No apps selected from the catalog."; return 0; }
  local apps app; IFS=',' read -ra apps <<< "$csv"
  for app in "${apps[@]}"; do
    _in_list "$app" "${STORE_APPS[@]}" || continue
    flatpak_install "$app" && \
      add_flatpak_shortcut "${STORE_LABEL[$app]:-$app}" "$app" "Apps"
  done
  log_ok "App selections processed: ${#apps[@]}"
}

# ---------------------------------------------------------------------------
# Fase console — perfis / controle parental (modo Kids)
# ---------------------------------------------------------------------------
# Segurança = impedimento casual (barra criança pequena). O cadeado real é
# trancar o modo desktop — ver child_mode_notes(). Gera perfis do Kodi: dono (vê
# tudo) + Kids (biblioteca limitada + trava por combinação de botões do controle).
kodi_child_profile() {
  local kids="$1" child="${2:-Kids}" ud profdir
  ud="$(kodi_userdata_dir)"
  profdir="$ud/profiles/$child"
  if [[ -e "$ud/profiles.xml" || -L "$ud/profiles.xml" ]]; then
    pending "Kodi: manage '$child' under Settings > Profiles. Existing profiles were preserved."
    return 0
  fi
  mkdir -p "$profdir"
  kodi_create_sources "$profdir/sources.xml" "Kids' Videos" "$kids" || return
  ( set -o noclobber; cat > "$ud/profiles.xml" ) <<EOF
<profiles>
  <lastloaded>0</lastloaded>
  <useloginscreen>true</useloginscreen>
  <autologin></autologin>
  <nextIdProfile>2</nextIdProfile>
  <profile>
    <name>Owner</name>
    <id>0</id>
    <directory pathversion="1">special://masterprofile/</directory>
    <lockmode>0</lockmode>
    <hasdatabases>true</hasdatabases>
    <canwritedatabases>true</canwritedatabases>
    <hassources>true</hassources>
    <canwritesources>true</canwritesources>
  </profile>
  <profile>
    <name>$child</name>
    <id>1</id>
    <directory pathversion="1">profiles/$child/</directory>
    <!-- lockmode 2 = gamepad: a controller button combination -->
    <lockmode>2</lockmode>
    <lockcode>-</lockcode>
    <hasdatabases>true</hasdatabases>
    <canwritedatabases>false</canwritedatabases>
    <hassources>true</hassources>
    <canwritesources>false</canwritesources>
    <locksettings>true</locksettings>
    <lockfiles>true</lockfiles>
    <lockmusic>true</lockmusic>
    <lockvideo>false</lockvideo>
    <lockpictures>true</lockpictures>
    <lockprograms>true</lockprograms>
    <lockaddonmanager>true</lockaddonmanager>
  </profile>
</profiles>
EOF
  pending "Kodi: set the gamepad lock for '$child' under Settings > Profiles."
  log_ok "Created Kodi profile '$child' with video source '$kids'."
}

# Passos manuais do gate no nível do Game Mode (não scriptável com confiança).
child_mode_notes() {
  pending "Steam parental controls: restrict access to the desktop and verify which shortcuts the child account can launch."
  pending "Test the Kodi shortcut with the child account in Game Mode."
}

# Controle de horário do Kids: gera um timer de usuário (systemd) que, fora da
# janela permitida, encerra o modo Kids. A AÇÃO de encerrar no Game Mode é
# finalizada na máquina (hook marcado abaixo); o resto é reproduzível pela receita.
setup_child_schedule() {
  local start="$1" end="$2"
  local time_pattern='^([01][0-9]|2[0-3]):[0-5][0-9]$'
  if ! [[ "$start" =~ $time_pattern && "$end" =~ $time_pattern && "$start" < "$end" ]]; then
    pending "Child profile: enter a valid same-day time window in HH:MM format."
    return 0
  fi
  local unitdir="$HOME/.config/systemd/user" script="$MC_DATA_DIR/child-enforce.sh"
  mkdir -p "$unitdir" "$MC_DATA_DIR"
  write_if_changed "$script" <<EOF
#!/usr/bin/env bash
# Child profile schedule check, generated by meu-console. Window: $start–$end.
start="$start"; end="$end"
now="\$(date +%H:%M)"
if [[ "\$now" < "\$start" || "\$now" > "\$end" ]]; then
  # Game Mode enforcement requires a separately validated integration.
  echo "[meu-console] Outside the schedule (\$now, allowed $start to $end)." >&2
fi
EOF
  chmod +x "$script"
  write_if_changed "$unitdir/meu-console-child.service" <<EOF
[Unit]
Description=meu-console — child profile schedule check

[Service]
Type=oneshot
ExecStart=$script
EOF
  write_if_changed "$unitdir/meu-console-child.timer" <<'EOF'
[Unit]
Description=meu-console — check child profile schedule

[Timer]
OnBootSec=2min
OnUnitActiveSec=5min

[Install]
WantedBy=timers.target
EOF
  pending "Child profile: the schedule check only reports hours. Time limits in Game Mode require a separate, validated setup."
  log_info "Created the child profile schedule check ($start to $end)."
}

# ---------------------------------------------------------------------------
# Fase console — wizard (captura decisões na receita; não muta o sistema)
# ---------------------------------------------------------------------------
wizard_console() {
  section "Console setup wizard"

  # Emulation — pasta das ROMs (SSD de jogos emulados) + front-end
  local roms; roms="$(ask_text "ROM library path" \
    "$(recipe_get roms_path || detect_roms_mount)")"
  recipe_set roms_path "$roms"

  local emu def_emu=1
  [[ "$(recipe_get emulation_frontend)" == es-de ]] && def_emu=2
  emu="$(ask_choice "Emulation frontend" "$def_emu" \
    "EmuDeck (recommended)" "ES-DE + RetroArch")"
  case "$emu" in ES-DE*) emu=es-de ;; *) emu=emudeck ;; esac
  recipe_set emulation_frontend "$emu"

  # Media center (biblioteca local offline, estilo streaming)
  local mc def_mc=1
  [[ "$(recipe_get media_center)" == none ]] && def_mc=2
  mc="$(ask_choice "Media center for your local library" "$def_mc" \
    "Kodi (recommended)" "None")"
  case "$mc" in None*) mc=none ;; *) mc=kodi ;; esac
  recipe_set media_center "$mc"

  # Acervo local (filmes/séries do usuário) → biblioteca offline estilo streaming
  if [[ "$mc" == kodi ]]; then
    local lib; lib="$(ask_text "Local movie and TV library path" \
      "$(recipe_get media_library_path || echo /mnt/media/movies)")"
    recipe_set media_library_path "$lib"
  fi

  local svc default first_streaming_default=y chosen=() previous_streaming=()
  if [[ -v RECIPE[streaming_services] ]]; then
    first_streaming_default=n
    IFS=',' read -ra previous_streaming <<< "${RECIPE[streaming_services]}"
  fi
  for svc in "${STREAMING_SERVICES[@]}"; do
    default="$first_streaming_default"
    if _in_list "$svc" "${previous_streaming[@]}"; then default=y; fi
    if ask_yes_no "Add streaming service: ${STREAMING_LABEL[$svc]:-$svc}?" "$default"; then
      chosen+=("$svc")
    fi
  done
  recipe_set streaming_services "$(IFS=,; printf '%s' "${chosen[*]:-}")"

  local app apps=() previous_apps=()
  IFS=',' read -ra previous_apps <<< "$(recipe_get store_apps || true)"
  for app in "${STORE_APPS[@]}"; do
    default=n
    if _in_list "$app" "${previous_apps[@]}"; then default=y; fi
    if ask_yes_no "Install catalog app: ${STORE_LABEL[$app]:-$app}?" "$default"; then
      apps+=("$app")
    fi
  done
  for app in "${previous_apps[@]}"; do
    if [[ -n "$app" ]] && ! _in_list "$app" "${STORE_APPS[@]}"; then apps+=("$app"); fi
  done
  recipe_set store_apps "$(IFS=,; printf '%s' "${apps[*]:-}")"

  default=y
  if [[ "$(recipe_get child_profile || true)" == no ]]; then default=n; fi
  if ask_yes_no "Create a child profile?" "$default"; then
    recipe_set child_profile yes
    local kids; kids="$(ask_text "Approved video library path for the child profile" \
      "$(recipe_get child_library_path || echo /mnt/media/kids)")"
    recipe_set child_library_path "$kids"
    local ts te
    ts="$(ask_text "Start time for the child profile (HH:MM)" \
      "$(recipe_get child_time_start || echo 09:00)")"
    te="$(ask_text "End time for the child profile (HH:MM)" \
      "$(recipe_get child_time_end || echo 20:00)")"
    recipe_set child_time_start "$ts"
    recipe_set child_time_end "$te"
  else
    recipe_set child_profile no
  fi

  log_ok "Console choices recorded in the recipe."
}

# ---------------------------------------------------------------------------
# Fase console — executor de IA (só o que ficou fora do catálogo)
# ---------------------------------------------------------------------------
_in_list() {
  local needle="$1"; shift; local x
  for x in "$@"; do [[ "$x" == "$needle" ]] && return 0; done
  return 1
}

# Lê a receita, acha apps fora do catálogo e aciona o harness
# propondo→confirmando. Em modo não-interativo NÃO executa nada sensível.
ai_execute_rest() {
  section "Apps outside the catalog"
  local csv extras=() apps app
  csv="$(recipe_get store_apps || true)"
  if [[ -n "$csv" ]]; then
    IFS=',' read -ra apps <<< "$csv"
    for app in "${apps[@]}"; do
      [[ -n "$app" ]] || continue
      _in_list "$app" "${STORE_APPS[@]}" || extras+=("$app")
    done
  fi
  if (( ${#extras[@]} == 0 )); then
    log_info "No apps selected outside the catalog."
    return 0
  fi
  pending "Review these apps outside the catalog and install each one separately: ${extras[*]}"
}

# ---------------------------------------------------------------------------
# Relatório + main
# ---------------------------------------------------------------------------
report() {
  section "Setup summary"
  echo "Local network information:"
  show_ip_mac
  echo "  If LAN SSH is configured: ssh $(id -un)@$(host_name).local"
  echo
  echo "Recipe saved to: $RECIPE_PATH"
  if (( ${#PENDING[@]} )); then
    echo; echo "Manual steps:"
    local p; for p in "${PENDING[@]}"; do echo "  - $p"; done
  fi
  echo
  if [[ -f "$MC_STATE_DIR/collections.list" ]]; then
    echo "Requested Steam collections (local manifest):"
    local c; while IFS= read -r c; do
      if [[ -n "$c" ]]; then echo "  - $c"; fi
    done < "$MC_STATE_DIR/collections.list"
    echo
  fi
  echo "Install Bazzite and complete Steam and streaming sign-in separately."
  echo "Use your own legally obtained ROM and BIOS files."
}

usage() {
  cat <<'EOF'
Usage: ./meu-console.sh [--plan | --apply | --help]

  --plan   Review proposed console selections without writing files (default).
  --apply  Apply changes to the current Bazzite user.
  --help   Show this help.

MEU_CONSOLE_INTERACTIVE=0 accepts the default options.
Recipe: ~/.config/meu-console/receita.conf
EOF
}

main() {
  set -Eeuo pipefail
  local mode="${1:---plan}"
  case "$mode" in
    -h|--help) usage; return 0 ;;
    --plan|--apply) ;;
    *) usage >&2; return 2 ;;
  esac

  require_bazzite_or_refuse
  is_nvidia_image || log_warn "For supported NVIDIA GPUs and Gaming Mode, use bazzite-deck-nvidia."

  recipe_init ""
  wizard_console
  if [[ "$mode" == --plan ]]; then
    section "Proposed console selections"
    local key
    for key in "${RECIPE_KEYS[@]}"; do
      if ! recipe_is_secret_key "$key"; then printf '%s=%s\n' "$key" "${RECIPE[$key]}"; fi
    done
    return 0
  fi

  mkdir -p "$MC_CONFIG_DIR" "$MC_STATE_DIR"

  # Foundation
  install_base_cli
  configure_git_identity
  if [[ -z "${SSH_CONNECTION:-}" ]] && ask_yes_no "Configure network priority, LAN SSH, and mDNS on this machine?" n; then
    configure_network
    enable_ssh_lan || pending "SSH setup was incomplete. Check the earlier output."
    enable_mdns
  else
    pending "Network, SSH, and mDNS settings were left as configured on this machine."
  fi
  install_ai_harness
  configure_ai_provider
  write_ai_guardrail
  validate_ai

  # Apply the recorded console choices.
  install_media_center
  if [[ "$(recipe_get child_profile || true)" == yes && "$(recipe_get media_center || true)" == kodi ]]; then
    kodi_child_profile "$(recipe_get child_library_path || true)"
    child_mode_notes
    local ts te
    ts="$(recipe_get child_time_start || true)"
    te="$(recipe_get child_time_end || true)"
    if [[ -n "$ts" && -n "$te" ]]; then setup_child_schedule "$ts" "$te"; fi
  fi
  setup_streaming
  install_emulation
  install_store_apps
  ai_execute_rest
  if [[ "$(recipe_get media_center || true)" == kodi ]]; then
    local lib; lib="$(recipe_get media_library_path || true)"
    if [[ -n "$lib" ]]; then kodi_local_library "$lib"; fi
  fi

  recipe_write
  report
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  main "$@"
fi
