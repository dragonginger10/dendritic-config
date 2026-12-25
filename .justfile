set quiet
alias s := switch
export NH_FLAKE := justfile_dir()
export NIX_CONFIG := "experimental-features = nix-command flakes"
host := `hostname`
user := `whoami`
default: check

fmt:
    nix fmt .

flake:
    nix run ".#write-flake"

check: fmt flake
    nix flake check

up: flake
    nix flake update
    git add ./flake.lock
    git commit -m "{{ datetime('%F') }}: updated flake.lock"

# list packages installed on a host (flags: --all, --scope <s>, --json)
pkgs target=host *flags:
    nu scripts/pkgs.nu {{ target }} {{ flags }}

test target=host:
    nh os build --show-trace --dry --hostname {{ target }}

# Quiet unless something fails: each step's output goes to a log that is
# printed (last 60 lines) only on failure.
switch target=host:
    #!/usr/bin/env bash
    log=$(mktemp -t "switch-{{ target }}.XXXXXX.log")
    step() {
        local name=$1
        shift
        echo "$name..."
        if ! "$@" >"$log" 2>&1; then
            echo -e "\e[31m$name failed\e[0m (full log: $log)"
            tail -n 60 "$log"
            exit 1
        fi
    }
    step "Formatting & checking" just check
    step "Building and switching {{ target }}" nh os switch --hostname {{ target }}
    rm -f "$log"
    echo -e "\e[32mSwitched {{ target }}\e[0m"

back:
    nh os rollback

home:
    nh home switch --configuration {{ user }} --offline 

vm target=host:
    nh os build-vm --hostname {{ target }} 
    ./result/bin/run-{{ target }}-vm

# deploy to a host, requires username and password
deploy target user ip:
    echo -e "\n=> Deploying to {{target}}"
    nh os switch \
        --hostname {{target}} \
        --target-host {{user}}@{{ip}} \
        --build-host {{user}}@{{ip}}
