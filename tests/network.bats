#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "detect_interfaces lists only Ethernet and Wi-Fi" {
  run detect_interfaces
  [[ "$output" == *"eth0 ethernet"* ]]
  [[ "$output" == *"wlan0 wifi"* ]]
  [[ "$output" != *lo* ]]
}

@test "set_connection_priority gives Ethernet higher priority and lower metric than Wi-Fi" {
  set_connection_priority eth0 wlan0
  log=$(stub_log_of nmcli)
  [[ "$log" == *"modify con-eth0 connection.autoconnect-priority 100 ipv4.route-metric 100 ipv6.route-metric 100"* ]]
  [[ "$log" == *"modify con-wlan0 connection.autoconnect-priority 90 ipv4.route-metric 200 ipv6.route-metric 200"* ]]
}

@test "set_connection_priority is idempotent when values already match" {
  export NM_CURRENT="100 100"
  set_connection_priority eth0
  ! stub_called nmcli
}

@test "configure_network defaults to Ethernet first and saves order in recipe" {
  export NM_DEVICES='wlan0:wifi:connected\neth0:ethernet:connected'
  configure_network
  [ "$(recipe_get net_priority)" = "eth0 wlan0" ]
}

@test "configure_network skips nmcli modify when keeping current settings" {
  INTERACTIVE=1
  configure_network <<<"3"
  ! stub_called nmcli
}

@test "enable_ssh_lan restricts firewall rule strictly to LAN subnet" {
  enable_ssh_lan
  log=$(stub_log_of firewall-cmd)
  [[ "$log" == *'source address="192.168.1.0/24" service name="ssh" accept'* ]]
  [[ "$log" != *"--add-service=ssh"* ]]
  [[ "$log" != *"0.0.0.0/0"* ]]
  [[ "$log" != *"zone=public"* && "$log" != *"zone=external"* ]]
}

@test "enable_ssh_lan removes open ssh service from zone when present" {
  export FW_HAS="--query-service=ssh"
  enable_ssh_lan
  stub_log_of firewall-cmd | grep -q -- "--remove-service=ssh"
}

@test "enable_ssh_lan refuses public IPv4 subnets" {
  export LAN_NET=8.8.8.0/24
  run enable_ssh_lan
  [ "$status" -ne 0 ]
  ! stub_log_of firewall-cmd | grep -q rich-rule
}

@test "enable_ssh_lan is idempotent when sshd is active and rule exists" {
  export ACTIVE_UNITS=sshd FW_HAS="rich-rule"
  enable_ssh_lan
  ! stub_log_of systemctl | grep -q "enable --now sshd"
  ! stub_log_of firewall-cmd | grep -q -- "--add-rich-rule"
}

@test "enable_ssh_lan key mode keeps password login enabled without authorized_keys" {
  enable_ssh_lan
  [ ! -e "$MEU_CONSOLE_ROOT/etc/ssh/sshd_config.d/50-meu-console.conf" ]
  [ "$(recipe_get ssh_auth)" = key ]
}

@test "enable_ssh_lan key mode disables password login when authorized_keys exists" {
  mkdir -p "$HOME/.ssh"; echo "ssh-ed25519 AAAA test" > "$HOME/.ssh/authorized_keys"
  enable_ssh_lan
  grep -q "^PasswordAuthentication no" "$MEU_CONSOLE_ROOT/etc/ssh/sshd_config.d/50-meu-console.conf"
}

@test "enable_mdns enables avahi-daemon and allows mdns in firewall" {
  enable_mdns
  stub_log_of systemctl | grep -q "enable --now avahi-daemon"
  stub_log_of firewall-cmd | grep -q -- "--add-service=mdns"
}

@test "enable_mdns is idempotent" {
  export ACTIVE_UNITS=avahi-daemon FW_HAS="--query-service=mdns"
  enable_mdns
  ! stub_called systemctl
  ! stub_log_of firewall-cmd | grep -q -- "--add-service"
}

@test "show_ip_mac prints IP, MAC, and .local hostname" {
  run show_ip_mac
  [[ "$output" == *"192.168.1.50"* ]]
  [[ "$output" == *"aa:bb:cc:dd:ee:ff"* ]]
  [[ "$output" == *".local"* ]]
}

@test "host_name returns only the short hostname for Avahi .local" {
  uname() { echo "console.domain.lan"; }
  [ "$(host_name)" = console ]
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
