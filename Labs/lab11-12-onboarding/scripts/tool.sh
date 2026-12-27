#!/usr/bin/env bash
set -euo pipefail
trap 'echo "tool.sh: error on line $LINENO" >&2' ERR
set -o errtrace   # the trap must also fire inside functions

# Small admin tool: shows the state of the machine and onboards a new employee.
# Exit codes: 0 ok, 1 could not do it, 2 wrong call, 3 account already exists.

readonly NAME_PATTERN='^[a-z][a-z0-9]{2,15}$'
readonly STAFF_GROUP="staff"

usage() {
    echo "Usage: tool.sh [disk | users | check NAME | newuser NAME | -h]"
}

show_help() {
    usage
    echo "  disk          disk usage"
    echo "  users         who is logged on"
    echo "  check NAME    show one account and its groups"
    echo "  newuser NAME  onboard a new employee (run with sudo)"
    echo "  (no argument) show the menu and ask"
}

# Wrong call: one line that says what to do, then the usage line, exit 2.
wrong_call() {
    echo "tool.sh: $1" >&2
    usage >&2
    exit 2
}

require_user_name() {
    local entry="$1" user="$2"
    if [[ -z "$user" ]]; then
        wrong_call "give a user name, for example: tool.sh $entry dabenova"
    fi
    if [[ ! "$user" =~ $NAME_PATTERN ]]; then
        wrong_call "user name must be 3-16 lowercase letters or digits, starting with a letter, got '$user'"
    fi
}

show_disk() {
    echo "Disk usage on $(hostname), $(date '+%Y-%m-%d %H:%M:%S')"
    df -h
}

show_users() {
    local sessions
    sessions="$(who)"
    echo "${sessions:-Nobody is logged on.}"
}

check_user() {
    local user="$1"
    if ! id "$user" 2>/dev/null; then
        echo "tool.sh: account '$user' does not exist" >&2
        exit 1
    fi
}

new_user() {
    local user="$1" attempt password_set="no"

    if [[ "$EUID" -ne 0 ]]; then
        echo "tool.sh: newuser needs root, run: sudo ./tool.sh newuser $user" >&2
        exit 1
    fi
    # This check comes before anything that changes the system.
    if id "$user" &>/dev/null; then
        echo "tool.sh: account '$user' already exists - nothing changed." >&2
        exit 3
    fi

    getent group "$STAFF_GROUP" >/dev/null || groupadd "$STAFF_GROUP"
    useradd -m -s /bin/bash -G "$STAFF_GROUP" "$user"
    chmod 750 "/home/$user"

    for attempt in 1 2 3; do
        if passwd "$user"; then
            password_set="yes"
            break
        fi
        echo "tool.sh: password not set (attempt $attempt of 3)" >&2
    done
    if [[ "$password_set" != "yes" ]]; then
        echo "tool.sh: '$user' was created but has no password and cannot log in. Run: sudo passwd $user && sudo chage -d 0 $user" >&2
        exit 1
    fi
    chage -d 0 "$user"

    echo "Account '$user' is ready:"
    id "$user"
    stat -c 'home %n, mode %a, owner %U' "/home/$user"
    LC_ALL=C chage -l "$user" | head -n 1
}

entry="${1:-}"
user="${*:2}"   # everything after the entry, so: check Dana Abenova -> 'Dana Abenova'

if [[ $# -eq 0 ]]; then
    echo "1) Disk usage"
    echo "2) Who is logged on"
    echo "3) Show one account and its groups"
    echo "4) Onboard a new employee"
    printf 'Choose 1-4: '
    read -r choice || true
    case "$choice" in
        1) entry="disk" ;;
        2) entry="users" ;;
        3) entry="check" ;;
        4) entry="newuser" ;;
        *) wrong_call "'$choice' is not on the menu. Choose 1, 2, 3 or 4." ;;
    esac
    if [[ "$entry" == "check" || "$entry" == "newuser" ]]; then
        printf 'User name: '
        read -r user || true
    fi
fi

case "$entry" in
    disk)      show_disk ;;
    users)     show_users ;;
    check)     require_user_name check "$user"; check_user "$user" ;;
    newuser)   require_user_name newuser "$user"; new_user "$user" ;;
    -h|--help) show_help ;;
    *)         wrong_call "'$entry' is not an entry. Use disk, users, check or newuser." ;;
esac
