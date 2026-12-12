#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "install_base_cli: brew por default e instala os pacotes" {
  install_base_cli
  stub_log_of brew | grep -q '^install .*git'
  stub_log_of brew | grep -q 'neovim'
  [ "$(recipe_get cli_method)" = brew ]
}
@test "install_base_cli: idempotente (tudo instalado = nada a fazer)" {
  export BREW_INSTALLED="${BASE_CLI_PKGS[*]}"
  install_base_cli
  ! stub_called brew
}
@test "install_base_cli: instala so o que falta" {
  export BREW_INSTALLED="git jq"
  install_base_cli
  ! stub_log_of brew | grep -qw jq
  stub_log_of brew | grep -qw tmux
}
@test "install_base_cli: sem camada visual (ghostty/fontes/tema)" {
  ! printf '%s\n' "${BASE_CLI_PKGS[@]}" | grep -Eiq 'ghostty|font|theme|starship'
}
@test "install_base_cli: distrobox cria a caixa uma vez e mapeia nomes do dnf" {
  INTERACTIVE=1
  install_base_cli <<<"2"
  stub_log_of distrobox | grep -q '^create'
  stub_log_of distrobox | grep -q 'fd-find'
  [ "$(recipe_get cli_method)" = distrobox ]
}
@test "install_base_cli: distrobox nao recria caixa existente" {
  export DISTROBOX_BOXES=meu-console-cli
  recipe_set cli_method distrobox
  install_base_cli
  ! stub_log_of distrobox | grep -q '^create'
}
@test "install_base_cli: falha clara se brew nao existe" {
  PATH="$(path_without brew)"
  BREW_BIN=/nao/existe run install_base_cli
  [ "$status" -ne 0 ]
  [[ "$output" == *brew* ]]
}
@test "configure_git_identity: grava nome/email quando vazios" {
  INTERACTIVE=1
  configure_git_identity <<<$'Fulano\nfulano@exemplo.com'
  [ "$(git config --global user.email)" = fulano@exemplo.com ]
  [ "$(git config --global user.name)" = Fulano ]
}
@test "configure_git_identity: nao-interativo sem valor nao inventa email" {
  configure_git_identity
  run git config --global user.email
  [ "$status" -ne 0 ]
}
@test "configure_git_identity: Enter mantem o email existente" {
  git config --global user.email ja@exemplo.com
  git config --global user.name Ja
  INTERACTIVE=1
  configure_git_identity <<<$'\n\n'
  [ "$(git config --global user.email)" = ja@exemplo.com ]
}
