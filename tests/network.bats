#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "detect_interfaces: lista so cabo e Wi-Fi" {
  run detect_interfaces
  [[ "$output" == *"eth0 ethernet"* ]]
  [[ "$output" == *"wlan0 wifi"* ]]
  [[ "$output" != *lo* ]]
}
@test "set_connection_priority: cabo com prioridade maior e metrica menor que Wi-Fi" {
  set_connection_priority eth0 wlan0
  log=$(stub_log_of nmcli)
  [[ "$log" == *"modify con-eth0 connection.autoconnect-priority 100 ipv4.route-metric 100 ipv6.route-metric 100"* ]]
  [[ "$log" == *"modify con-wlan0 connection.autoconnect-priority 90 ipv4.route-metric 200 ipv6.route-metric 200"* ]]
}
@test "set_connection_priority: idempotente (valores ja corretos = no-op)" {
  export NM_CURRENT="100 100"
  set_connection_priority eth0
  ! stub_called nmcli
}
@test "configure_network: default = cabo primeiro, grava a ordem na receita" {
  export NM_DEVICES='wlan0:wifi:connected\neth0:ethernet:connected'
  configure_network
  [ "$(recipe_get net_priority)" = "eth0 wlan0" ]
}
@test "configure_network: 'nao mexer' nao chama nmcli modify" {
  INTERACTIVE=1
  configure_network <<<"3"
  ! stub_called nmcli
}
@test "enable_ssh_lan: regra so para a sub-rede da LAN, nunca aberta" {
  enable_ssh_lan
  log=$(stub_log_of firewall-cmd)
  [[ "$log" == *'source address="192.168.1.0/24" service name="ssh" accept'* ]]
  [[ "$log" != *"--add-service=ssh"* ]]
  [[ "$log" != *"0.0.0.0/0"* ]]
  [[ "$log" != *"zone=public"* && "$log" != *"zone=external"* ]]
}
@test "enable_ssh_lan: remove o ssh aberto da zona se existir" {
  export FW_HAS="--query-service=ssh"
  enable_ssh_lan
  stub_log_of firewall-cmd | grep -q -- "--remove-service=ssh"
}
@test "enable_ssh_lan: recusa sub-rede publica" {
  export LAN_NET=8.8.8.0/24
  run enable_ssh_lan
  [ "$status" -ne 0 ]
  ! stub_log_of firewall-cmd | grep -q rich-rule
}
@test "enable_ssh_lan: idempotente (sshd ativo e regra existente = no-op)" {
  export ACTIVE_UNITS=sshd FW_HAS="rich-rule"
  enable_ssh_lan
  ! stub_log_of systemctl | grep -q "enable --now sshd"
  ! stub_log_of firewall-cmd | grep -q -- "--add-rich-rule"
}
@test "enable_ssh_lan: modo chave sem authorized_keys NAO desliga senha" {
  enable_ssh_lan
  [ ! -e "$MEU_CONSOLE_ROOT/etc/ssh/sshd_config.d/50-meu-console.conf" ]
  [ "$(recipe_get ssh_auth)" = key ]
}
@test "enable_ssh_lan: modo chave com authorized_keys desliga senha" {
  mkdir -p "$HOME/.ssh"; echo "ssh-ed25519 AAAA teste" > "$HOME/.ssh/authorized_keys"
  enable_ssh_lan
  grep -q "^PasswordAuthentication no" "$MEU_CONSOLE_ROOT/etc/ssh/sshd_config.d/50-meu-console.conf"
}
@test "enable_mdns: ativa avahi e libera mdns" {
  enable_mdns
  stub_log_of systemctl | grep -q "enable --now avahi-daemon"
  stub_log_of firewall-cmd | grep -q -- "--add-service=mdns"
}
@test "enable_mdns: idempotente" {
  export ACTIVE_UNITS=avahi-daemon FW_HAS="--query-service=mdns"
  enable_mdns
  ! stub_called systemctl
  ! stub_log_of firewall-cmd | grep -q -- "--add-service"
}
@test "show_ip_mac: imprime IP, MAC e .local" {
  run show_ip_mac
  [[ "$output" == *"192.168.1.50"* ]]
  [[ "$output" == *"aa:bb:cc:dd:ee:ff"* ]]
  [[ "$output" == *".local"* ]]
}
@test "host_name: usa so o nome curto (Avahi publica <nome>.local)" {
  uname() { echo "caixa.dominio.lan"; }
  [ "$(host_name)" = caixa ]
}

@test "enable_ssh_lan reloads the live firewall when removing a broad SSH service" {
  export FW_HAS="--query-service=ssh rich-rule"
  enable_ssh_lan
  stub_log_of firewall-cmd | grep -q -- '--remove-service=ssh'
  stub_log_of firewall-cmd | grep -q -- '--reload'
}

@test "enable_ssh_lan leaves sshd stopped when the firewall rejects the source rule" {
  as_root() {
    if [[ "$*" == *--add-rich-rule* ]]; then return 1; fi
    "$@"
  }
  run enable_ssh_lan
  [ "$status" -ne 0 ]
  ! stub_called systemctl
}
