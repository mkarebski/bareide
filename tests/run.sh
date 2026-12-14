#!/bin/sh
set -eu

repo_root=$(realpath -- "$(dirname -- "$0")/..")
cd "$repo_root"

for program in git nvim wezterm rg; do
    command -v "$program" >/dev/null 2>&1 || {
        printf 'Install %s before running the BareIDE tests.\n' "$program" >&2
        exit 1
    }
done

test_dir=$(mktemp -d)
trap 'rm -rf -- "$test_dir"' EXIT
export BAREIDE_TEST_ROOT="$repo_root"
export BAREIDE_TEST_DIR="$test_dir"
BAREIDE_TEST_NVIM_DATA=$(nvim --clean --headless -i NONE -c 'lua io.write(vim.fn.stdpath("data"))' -c 'qa!')
export BAREIDE_TEST_NVIM_DATA
export XDG_CACHE_HOME="$test_dir/cache"
export XDG_STATE_HOME="$test_dir/state"
export XDG_DATA_HOME="$test_dir/data"
export NVIM_LOG_FILE="$test_dir/nvim.log"

mkdir -p "$test_dir/bin" "$test_dir/project folder"
ln -s "$repo_root/bareide" "$test_dir/bin/bareide"
version=$(cat "$repo_root/VERSION")
test "$(PATH="$test_dir/bin:$PATH" bareide --version)" = "BareIDE $version"
cat > "$test_dir/bin/wezterm" <<'EOF'
#!/bin/sh
if [ "${1-}" = cli ]; then
    printf '%s\n' "$@" > "$BAREIDE_TEST_DIR/wezterm-cli"
    exit 0
fi
printf '%s\n' "${BAREIDE_THEME-}" "${BAREIDE_VERSION-}" "${BAREIDE_WELCOME-}" "${BAREIDE_PROJECT_DIR-}" "${BAREIDE_SESSION-}" "$@"
EOF
chmod +x "$test_dir/bin/wezterm"

for theme in light dark; do
    if [ "$theme" = light ]; then
        set -- "$test_dir/project folder"
    else
        set -- --theme dark "$test_dir/project folder"
    fi
    expected=$(printf '%s\n' "$theme" "$version" 0 "$test_dir/project folder" 0 --config-file "$repo_root/wezterm.lua" start \
        --always-new-process --cwd "$test_dir/project folder" -- nvim -S "$repo_root/bareide.lua")
    actual=$(PATH="$test_dir/bin:$PATH" bareide "$@")
    if [ "$actual" != "$expected" ]; then
        printf 'The launcher passed unexpected arguments for the %s theme.\n%s\n' "$theme" "$actual" >&2
        exit 1
    fi
    output=$(BAREIDE_THEME="$theme" BAREIDE_VERSION="$version" wezterm --config-file "$repo_root/tests/wezterm.lua" show-keys --lua 2>&1)
    if ! printf '%s\n' "$output" | grep -Fq 'WezTerm layout, theme and key bindings OK'; then
        printf '%s\n' "$output" >&2
        exit 1
    fi
    printf 'WezTerm layout, theme and key bindings OK (%s)\n' "$theme"
done

expected=$(printf '%s\n' dark "$version" 1 "" 1 --config-file "$repo_root/wezterm.lua" start \
    --always-new-process --cwd "$repo_root" -- nvim -u NONE -i NONE -n -S "$repo_root/welcome.lua")
test "$(PATH="$test_dir/bin:$PATH" bareide --session --theme dark)" = "$expected"
expected=$(printf '%s\n' dark "$version" 0 "$test_dir/project folder" 1 --config-file "$repo_root/wezterm.lua" start \
    --always-new-process --cwd "$test_dir/project folder" -- nvim -S "$repo_root/bareide.lua")
test "$(PATH="$test_dir/bin:$PATH" bareide --theme dark --session "$test_dir/project folder")" = "$expected"
test "$(PATH="$test_dir/bin:$PATH" bareide --help | head -n 1)" = 'Usage: bareide [--theme light|dark] [--session] [project-directory]'
output=$(BAREIDE_WELCOME=1 BAREIDE_VERSION="$version" wezterm --config-file "$repo_root/tests/wezterm.lua" show-keys --lua 2>&1)
if ! printf '%s\n' "$output" | grep -Fq 'WezTerm layout, theme and key bindings OK'; then
    printf '%s\n' "$output" >&2
    exit 1
fi

if PATH="$test_dir/bin:$PATH" bareide "$test_dir/missing" >/dev/null 2>&1; then
    printf 'The launcher accepted a missing project directory.\n' >&2
    exit 1
fi

for theme in light dark; do
    mkdir -p "$test_dir/$theme project"
    PATH="$test_dir/bin:$PATH" BAREIDE_SESSION=0 BAREIDE_THEME="$theme" BAREIDE_PROJECT_DIR="$test_dir/$theme project" \
        nvim --clean --headless -i NONE -l "$repo_root/tests/neovim.lua"
done
XDG_STATE_HOME="$test_dir/welcome-state" BAREIDE_THEME=dark BAREIDE_SESSION=0 \
    nvim -u NONE --headless -i NONE -n -l "$repo_root/tests/welcome.lua"

mkdir -p "$test_dir/session project" "$test_dir/other session project"
run_session_check() {
    BAREIDE_PROJECT_DIR="$1" BAREIDE_SESSION="$2" BAREIDE_THEME=light \
        nvim --clean --headless -i NONE -n -l "$repo_root/tests/neovim.lua" "$3"
}
session_project="$test_dir/session project"
run_session_check "$session_project" 1 save
printf '%s\n' 'changed while the editor was closed' 'second line of left.txt' 'third line of left.txt' > "$session_project/left.txt"
run_session_check "$session_project" 0 fresh
run_session_check "$test_dir/other session project" 1 fresh
run_session_check "$session_project" 1 dirty
run_session_check "$session_project" 1 restore

printf 'All BareIDE regression checks passed.\n'
