#!/usr/bin/env bats
load helpers
setup() { setup_isolated; recipe_init "$BATS_TEST_TMPDIR/r.conf"; }

@test "install_base_cli defaults to brew and installs missing packages" {
  install_base_cli
  stub_log_of brew | grep -q '^install .*git'
  stub_log_of brew | grep -q 'neovim'
  [ "$(recipe_get cli_method)" = brew ]
}

@test "install_base_cli is idempotent when all packages are installed" {
  export BREW_INSTALLED="${BASE_CLI_PKGS[*]}"
  install_base_cli
  ! stub_called brew
}

@test "install_base_cli installs only missing packages" {
  export BREW_INSTALLED="git jq"
  install_base_cli
  ! stub_log_of brew | grep -qw jq
  stub_log_of brew | grep -qw tmux
}

@test "install_base_cli omits visual terminal tools" {
  ! printf '%s\n' "${BASE_CLI_PKGS[@]}" | grep -Eiq 'ghostty|font|theme|starship'
}

@test "install_base_cli creates distrobox once and maps dnf package names" {
  INTERACTIVE=1
  install_base_cli <<<"2"
  stub_log_of distrobox | grep -q '^create'
  stub_log_of distrobox | grep -q 'fd-find'
  [ "$(recipe_get cli_method)" = distrobox ]
}

@test "install_base_cli does not recreate an existing distrobox container" {
  export DISTROBOX_BOXES=meu-console-cli
  recipe_set cli_method distrobox
  install_base_cli
  ! stub_log_of distrobox | grep -q '^create'
}

@test "install_base_cli reports a clear error when brew is unavailable" {
  PATH="$(path_without brew)"
  BREW_BIN=/does/not/exist run install_base_cli
  [ "$status" -ne 0 ]
  [[ "$output" == *brew* ]]
}

@test "configure_git_identity writes name and email when unset" {
  INTERACTIVE=1
  configure_git_identity <<<$'Alex Example\nalex@example.com'
  [ "$(git config --global user.email)" = alex@example.com ]
  [ "$(git config --global user.name)" = "Alex Example" ]
}

@test "configure_git_identity does not invent an email in non-interactive mode" {
  configure_git_identity
  run git config --global user.email
  [ "$status" -ne 0 ]
}

@test "configure_git_identity preserves existing identity on Enter" {
  git config --global user.email existing@example.com
  git config --global user.name Existing
  INTERACTIVE=1
  configure_git_identity <<<$'\n\n'
  [ "$(git config --global user.email)" = existing@example.com ]
}
