#!/usr/bin/env bash
# meu-console.sh — transforma uma Bazzite limpa num console de games + central
# multimídia operável pelo controle. Família meu-* (open source, forkável).
#
# Fase atual: FUNDAÇÃO — base CLI, rede/SSH só-LAN + mDNS, motor de IA, receita.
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

# ---------------------------------------------------------------------------
# Caminhos (tudo fora do repo)
# ---------------------------------------------------------------------------
MC_CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/meu-console"
MC_STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/meu-console"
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
  local prompt="$1" def="${2:-s}" ans hint="[S/n]"
  [[ "$def" == n ]] && hint="[s/N]"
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
    log_error "ask_choice: 1 a 3 opções (recebeu ${#opts[@]})"
    return 2
  fi
  if [[ "$INTERACTIVE" == 1 ]]; then
    printf '%s\n' "$prompt" >&2
    for i in "${!opts[@]}"; do
      local mark=" "; (( i + 1 == def )) && mark="*"
      printf '  %s %d) %s\n' "$mark" "$((i + 1))" "${opts[i]}" >&2
    done
    printf 'Escolha [%d]: ' "$def" >&2
    read -r ans || ans=""
  fi
  ans="${ans:-$def}"
  if ! [[ "$ans" =~ ^[0-9]+$ ]] || (( ans < 1 || ans > ${#opts[@]} )); then
    log_warn "opção inválida '$ans' — usando a padrão ($def)"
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
  local f="$1" mode="${2:-}" tmp
  tmp="$(mktemp)"
  cat > "$tmp"
  if [[ -f "$f" ]] && cmp -s "$tmp" "$f"; then rm -f "$tmp"; return 0; fi
  if [[ "$mode" == root ]]; then
    [[ -e "$f" ]] && as_root cp -a -- "$f" "$f.bak-$(timestamp)"
    as_root mkdir -p "$(dirname "$f")"
    as_root cp -- "$tmp" "$f"
  else
    backup_file "$f"
    mkdir -p "$(dirname "$f")"
    cp -- "$tmp" "$f"
  fi
  rm -f "$tmp"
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
    log_error "Este script só roda na Bazzite (https://bazzite.gg)."
    log_error "Sistema detectado: $(os_release_field PRETTY_NAME || echo desconhecido). Nada foi alterado."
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
  if ! [[ "$k" =~ ^[a-z0-9_]+$ ]]; then log_error "receita: chave inválida '$k'"; return 1; fi
  if recipe_is_secret_key "$k"; then
    log_error "receita: '$k' parece segredo — segredos nunca vão na receita"; return 1
  fi
  if [[ "$v" == *$'\n'* ]]; then log_error "receita: valor multilinha em '$k'"; return 1; fi
  [[ -v "RECIPE[$k]" ]] || RECIPE_KEYS+=("$k")
  RECIPE[$k]="$v"
}

recipe_get() { [[ -v "RECIPE[$1]" ]] && printf '%s\n' "${RECIPE[$1]}"; }

recipe_write() {
  [[ -n "$RECIPE_PATH" ]] || { log_error "recipe_write sem recipe_init"; return 1; }
  local k
  {
    echo "# Receita do meu-console — gerada pelo script. Não edite à mão:"
    echo "# rode ./meu-console.sh de novo e responda as perguntas."
    echo "# Não contém segredos (chaves ficam em secrets.env, chmod 600)."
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
  section "Base CLI (programas, sem camada visual)"
  local def=1 method
  [[ "$(recipe_get cli_method)" == distrobox ]] && def=2
  method="$(ask_choice "Como instalar os programas de linha de comando?" "$def" \
    "brew (recomendado na Bazzite)" "distrobox (caixa Fedora isolada)")"
  method="${method%% *}"
  recipe_set cli_method "$method"

  if [[ "$method" == brew ]]; then
    local brew; brew="$(find_brew)" || {
      log_error "brew não encontrado (a Bazzite traz o Homebrew; tente: ujust install-brew ou reinicie após o 1º boot)."
      return 1
    }
    local installed missing=() p
    installed=" $("$brew" list --formula -1 2>/dev/null | tr '\n' ' ') "
    for p in "${BASE_CLI_PKGS[@]}"; do
      [[ "$installed" == *" $p "* ]] || missing+=("$p")
    done
    if (( ${#missing[@]} == 0 )); then log_ok "base CLI já instalada"; return 0; fi
    log_info "instalando via brew: ${missing[*]}"
    "$brew" install "${missing[@]}"
  else
    have distrobox || { log_error "distrobox não encontrado"; return 1; }
    if ! distrobox list 2>/dev/null | awk -F'|' '{gsub(/ /,"",$2); print $2}' | grep -qx "$DISTROBOX_NAME"; then
      log_info "criando a caixa $DISTROBOX_NAME"
      distrobox create --yes --name "$DISTROBOX_NAME" --image "$DISTROBOX_IMAGE"
    fi
    local pkgs=() p
    for p in "${BASE_CLI_PKGS[@]}"; do pkgs+=("${DNF_NAME[$p]:-$p}"); done
    log_info "instalando na caixa: ${pkgs[*]}"
    distrobox enter "$DISTROBOX_NAME" -- sudo dnf install -y "${pkgs[@]}"
    pending "Programas ficam na caixa '$DISTROBOX_NAME': entre com 'distrobox enter $DISTROBOX_NAME'."
  fi
  log_ok "base CLI pronta"
}

configure_git_identity() {
  have git || return 0
  local name email
  name="$(git config --global user.name || true)"
  email="$(git config --global user.email || true)"
  name="$(ask_text "Seu nome para o git" "$name")"
  email="$(ask_text "Seu e-mail do git (o mesmo da sua conta GitHub)" "$email")"
  if [[ -z "$name" || -z "$email" ]]; then
    log_warn "git sem nome/e-mail — configure depois com: git config --global user.email ..."
    pending "Configurar o git: git config --global user.name/user.email"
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
    if [[ -z "$con" ]]; then log_warn "$dev sem conexão ativa — pulando"; continue; fi
    cur="$(nmcli -g connection.autoconnect-priority,ipv4.route-metric connection show "$con" 2>/dev/null | tr '\n' ' ')"
    if [[ "$cur" == "$prio $metric " ]]; then
      log_ok "$dev ($con): prioridade $prio / métrica $metric já aplicadas"; continue
    fi
    as_root nmcli connection modify "$con" connection.autoconnect-priority "$prio" \
      ipv4.route-metric "$metric" ipv6.route-metric "$metric"
    log_ok "$dev ($con): prioridade $prio / métrica $metric"
  done
}

configure_network() {
  section "Rede (ordem de preferência / failover)"
  local devs=() eth=() wifi=() d t _
  while read -r d t _; do
    [[ -z "$d" ]] && continue
    devs+=("$d"); [[ "$t" == ethernet ]] && eth+=("$d") || wifi+=("$d")
  done < <(detect_interfaces)
  if (( ${#devs[@]} == 0 )); then log_warn "nenhuma interface de rede gerenciada encontrada"; return 0; fi
  log_info "interfaces: ${devs[*]}"
  local choice order=()
  choice="$(ask_choice "Qual conexão a máquina deve preferir?" 1 \
    "cabo primeiro, Wi-Fi de reserva" "Wi-Fi primeiro" "não mexer na rede")"
  case "$choice" in
    cabo*)  order=("${eth[@]}" "${wifi[@]}") ;;
    Wi-Fi*) order=("${wifi[@]}" "${eth[@]}") ;;
    *) recipe_set net_priority none; log_info "rede mantida como está"; return 0 ;;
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
  section "SSH (só rede local)"
  local net zone rule auth
  net="$(lan_subnet)"
  if [[ -z "$net" ]] || ! is_private_net "$net"; then
    log_error "sub-rede '${net:-?}' não é de rede local privada — SSH NÃO foi liberado."
    return 1
  fi
  recipe_set ssh_lan_subnet "$net"

  if systemctl is-active --quiet sshd; then log_ok "sshd já ativo"
  else as_root systemctl enable --now sshd; log_ok "sshd habilitado"; fi

  zone="$(firewall-cmd --get-default-zone 2>/dev/null)"
  rule="rule family=\"ipv4\" source address=\"$net\" service name=\"ssh\" accept"
  if firewall-cmd --permanent --zone="$zone" --query-service=ssh >/dev/null 2>&1; then
    log_info "zona $zone liberava SSH para qualquer origem — restringindo à LAN"
    as_root firewall-cmd --permanent --zone="$zone" --remove-service=ssh
  fi
  if firewall-cmd --permanent --zone="$zone" --query-rich-rule="$rule" >/dev/null 2>&1; then
    log_ok "firewall: SSH já restrito a $net"
  else
    as_root firewall-cmd --permanent --zone="$zone" --add-rich-rule="$rule"
    as_root firewall-cmd --reload
    log_ok "firewall: SSH liberado só para $net (zona $zone)"
  fi

  auth="$(ask_choice "Como entrar por SSH?" 1 \
    "só chave (desliga senha quando houver chave)" "chave ou senha")"
  local dropin="$MEU_CONSOLE_ROOT/etc/ssh/sshd_config.d/50-meu-console.conf"
  if [[ "$auth" == só* ]]; then
    recipe_set ssh_auth key
    if [[ -s "$HOME/.ssh/authorized_keys" ]]; then
      printf '# gerado pelo meu-console\nPasswordAuthentication no\nKbdInteractiveAuthentication no\n' \
        | write_if_changed "$dropin" root
      as_root systemctl reload sshd 2>/dev/null || true
      log_ok "SSH só por chave"
    else
      log_warn "nenhuma chave em ~/.ssh/authorized_keys — senha continua ligada por enquanto."
      pending "Copie sua chave: ssh-copy-id $(id -un)@$(host_name).local — e rode o script de novo p/ desligar a senha."
    fi
  else
    recipe_set ssh_auth key+password
    if [[ -e "$dropin" ]]; then
      as_root mv -- "$dropin" "$dropin.bak-$(timestamp)"
      as_root systemctl reload sshd 2>/dev/null || true
    fi
    log_ok "SSH aceita chave ou senha"
  fi
}

enable_mdns() {
  local zone
  if systemctl is-active --quiet avahi-daemon; then log_ok "avahi (mDNS) já ativo"
  else as_root systemctl enable --now avahi-daemon; log_ok "avahi (mDNS) habilitado"; fi
  zone="$(firewall-cmd --get-default-zone 2>/dev/null)"
  if ! firewall-cmd --permanent --zone="$zone" --query-service=mdns >/dev/null 2>&1; then
    as_root firewall-cmd --permanent --zone="$zone" --add-service=mdns
    as_root firewall-cmd --reload
  fi
  log_ok "acesso por nome: $(host_name).local"
}

show_ip_mac() {
  local dev ipaddr mac
  dev="$(default_dev)"
  if [[ -z "$dev" ]]; then echo "Sem rota padrão — sem rede?"; return 0; fi
  ipaddr="$(ip -4 -o addr show dev "$dev" 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n1)"
  mac="$(ip link show dev "$dev" 2>/dev/null | awk '/link\/ether/{print $2}')"
  printf '  Nome:  %s.local   (padrão — funciona mesmo se o IP mudar)\n' "$(host_name)"
  printf '  IP:    %s   (interface %s, via DHCP)\n' "${ipaddr:-?}" "$dev"
  printf '  MAC:   %s   (use IP+MAC p/ reserva opcional no roteador)\n' "${mac:-?}"
}

# ---------------------------------------------------------------------------
# Etapa 3 — Motor de IA (Command Code, pluggable; chave fora do repo)
# ---------------------------------------------------------------------------
install_ai_harness() {
  section "Motor de IA"
  local choice
  choice="$(ask_choice "Instalar o agente de IA (escotilha p/ o que o script não cobre)?" 1 \
    "Command Code (padrão)" "nenhum agora")"
  if [[ "$choice" == nenhum* ]]; then recipe_set ai_harness none; log_info "sem agente de IA"; return 0; fi
  recipe_set ai_harness command-code
  if have cmd && cmd --version >/dev/null 2>&1; then log_ok "Command Code já instalado"; return 0; fi
  have npm || { log_error "npm não encontrado (a base CLI instala 'node' via brew)"; return 1; }
  log_info "instalando Command Code (npm i -g $AI_HARNESS_PKG)"
  npm i -g "$AI_HARNESS_PKG@latest"
  log_ok "Command Code instalado (comando: cmd)"
}

configure_ai_provider() {
  [[ "$(recipe_get ai_harness)" == none ]] && return 0
  local choice
  choice="$(ask_choice "Como o agente faz login?" 1 \
    "conta Command Code (cmd login, no navegador)" "chave de API (fica em secrets.env)" "configurar depois")"
  case "$choice" in
    conta*) recipe_set ai_auth login
            pending "Faça login do agente: cmd login" ;;
    chave*) recipe_set ai_auth api-key
            store_ai_key ;;
    *)      recipe_set ai_auth later
            pending "Configure o agente depois: cmd login" ;;
  esac
}

# Lê a chave (oculta) e grava em secrets.env (chmod 600). Nunca na receita.
store_ai_key() {
  local key="" f="$MC_CONFIG_DIR/secrets.env"
  if [[ -t 0 ]]; then printf 'Cole a chave de API (não aparece na tela): ' >&2; read -rs key; echo >&2
  else read -r key || true; fi
  if [[ -z "$key" ]]; then log_warn "nenhuma chave informada — configure depois"; return 0; fi
  ( umask 077
    mkdir -p "$MC_CONFIG_DIR"
    printf '# segredos do meu-console — NÃO versionar\nCOMMAND_CODE_API_KEY=%q\n' "$key" > "$f" )
  chmod 600 "$f"
  log_ok "chave guardada em $f (chmod 600)"
}

write_ai_guardrail() {
  local g="$MC_CONFIG_DIR/ai-guardrail.md"
  mkdir -p "$MC_CONFIG_DIR" "$MC_STATE_DIR"
  write_if_changed "$g" <<EOF
# Guarda-corpo do agente de IA — meu-console

Você é o agente que termina a configuração do console a partir da receita
($MC_CONFIG_DIR/receita.conf). Regras inegociáveis:

1. **Propor → confirmar.** Antes de qualquer ação sensível (instalar/remover
   pacote, mexer em serviço, rede, firewall, boot, arquivos fora de \$HOME),
   descreva o que vai fazer e espere confirmação explícita do usuário.
2. **Nunca sudo silencioso.** Todo comando com sudo/pkexec/rpm-ostree é proposto
   e confirmado um a um. Nada de "--yes" escondido.
3. **Registre tudo** em $MC_STATE_DIR/ai-actions.log: data, comando, resultado.
4. **Prefira** Flatpak > brew > distrobox > rpm-ostree (layering só em último caso).
   CLI antes de clicar na tela.
5. **Sem pirataria.** Nada de baixar ROMs, BIOS protegidas, addons piratas ou
   burlar DRM. Só jogos Steam, ROMs do próprio usuário e assinaturas dele.
6. **Sem segredos em arquivo versionável** nem na receita. Credenciais o usuário
   digita na hora.
7. **Sem exposição à internet.** Nada de port-forward, túnel ou Cloudflare;
   SSH fica só na LAN.
8. **Não reiniciar nem deslogar** por conta própria: avise o que falta aplicar.
EOF
  log_ok "guarda-corpo da IA em $g"
}

validate_ai() {
  [[ "$(recipe_get ai_harness)" == command-code ]] || return 0
  local f="$MC_CONFIG_DIR/secrets.env" out
  # shellcheck source=/dev/null
  if out="$( set -a; [[ -r "$f" ]] && source "$f"; set +a
             timeout 90 cmd -p "Responda apenas: ok" --max-turns 1 </dev/null 2>&1 )"; then
    log_ok "agente respondeu: ${out:0:60}"
  else
    log_warn "o agente não respondeu (falta login?). Rode: cmd login — e teste com: cmd -p 'oi'"
  fi
  return 0
}

# ---------------------------------------------------------------------------
# Relatório + main
# ---------------------------------------------------------------------------
report() {
  section "Pronto — resumo"
  echo "Acesso SSH na rede local:"
  show_ip_mac
  echo "  Entrar: ssh $(id -un)@$(host_name).local"
  echo
  echo "Receita salva em: $RECIPE_PATH"
  if (( ${#PENDING[@]} )); then
    echo; echo "Falta você fazer:"
    local p; for p in "${PENDING[@]}"; do echo "  - $p"; done
  fi
  echo
  echo "Lembretes: SO e driver (imagem bazzite-nvidia) são manuais; o Home Assistant"
  echo "roda numa caixa separada (futuro). Nada foi reiniciado — se a rede/SSH não"
  echo "responder como esperado, reinicie quando for conveniente."
}

usage() {
  cat <<'EOF'
Uso: ./meu-console.sh [--help]

Prepara uma Bazzite limpa como console de sala (fase atual: fundação —
base CLI, rede/SSH só-LAN + mDNS e agente de IA). Pergunta na hora
(Enter = padrão) e grava as respostas numa receita em
~/.config/meu-console/receita.conf. Seguro rodar mais de uma vez.

  MEU_CONSOLE_INTERACTIVE=0   não pergunta nada; usa os padrões
EOF
}

main() {
  set -Eeuo pipefail
  case "${1:-}" in -h|--help) usage; return 0 ;; esac

  require_bazzite_or_refuse
  is_nvidia_image || log_warn "imagem sem 'nvidia' — para a RTX use bazzite-nvidia (rebase é manual)."

  mkdir -p "$MC_CONFIG_DIR" "$MC_STATE_DIR"
  recipe_init ""

  install_base_cli
  configure_git_identity
  configure_network
  enable_ssh_lan || pending "SSH não configurado (veja a mensagem acima)."
  enable_mdns
  install_ai_harness
  configure_ai_provider
  write_ai_guardrail
  validate_ai
  # Próximos planos entram aqui: wizard/console, emulação, mídia, streaming,
  # loja de apps e executor de IA.

  recipe_write
  report
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  main "$@"
fi
