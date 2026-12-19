#!/usr/bin/env bash
# Disposable Samba AD domain. Run only in a fresh Debian container named dc1.
set -euo pipefail
fail() { printf 'FAIL %s\n' "$*" >&2; exit 1; }
[[ -f /.dockerenv && $HOSTNAME == dc1 && $EUID == 0 && ! -e /etc/samba/smb.conf ]] ||
    fail "Use an empty dc1 container with no host mounts."

install_domain() {
    export DEBIAN_FRONTEND=noninteractive
    apt-get -qq update
    apt-get -qq install -y --no-install-recommends samba-ad-dc samba-ad-provision \
        libnss-winbind smbclient >/dev/null
    samba --version
    mv /etc/samba/smb.conf /etc/samba/smb.conf.original
    # Keep ACL metadata in the container's user xattrs. No shell users or other exports.
    samba-tool domain provision --server-role=dc --realm=RIDGE.TEST --domain=RIDGE \
        --host-name=dc1 --dns-backend=SAMBA_INTERNAL --adminpass="$(new_password)" \
        --option='acl_xattr:security_acl_name=user.NTACL'
    sed -i '/^\[global\]/a\    acl_xattr:security_acl_name = user.NTACL' /etc/samba/smb.conf
}

new_password() { printf 'Rd7!%s' "$(cat /proc/sys/kernel/random/uuid)"; }
fort='OU=Fort Ridgeline'
battalion="OU=42nd Battalion,$fort"
company="OU=Alpha Company,$battalion"
p1="OU=1st Platoon,$company"
p2="OU=2nd Platoon,$company"
groups="OU=Groups,$fort"

create_directory() {
    for ou in "$fort" "$battalion" "$company" "$p1" "$p2" "$groups"; do
        samba-tool ou add "$ou"
    done
    for platoon in P1 P2; do
        role="GG_A_$platoon"
        readers="DL_A_${platoon}_R"
        samba-tool group add "$role" --groupou="$groups" --group-scope=Global --group-type=Security
        samba-tool group add "$readers" --groupou="$groups" --group-scope=Domain --group-type=Security
        samba-tool group addmembers "$readers" "$role"
        install -d -m 0755 "/srv/$platoon"
        printf '%s\n' "$platoon" >"/srv/$platoon/marker.txt"
        cat >>/etc/samba/smb.conf <<EOF

[A-$platoon]
    path = /srv/$platoon
    valid users = @RIDGE\\$readers
    guest ok = no
    read only = yes
EOF
    done

    for account in alex.reed jo.park; do
        secret=$(new_password)
        samba-tool user create "$account" "$secret" --userou="$p1"
        (umask 077; printf 'username = %s\npassword = %s\ndomain = RIDGE\n' \
            "$account" "$secret" >"/root/$account.auth")
        unset secret
        samba-tool group addmembers GG_A_P1 "$account"
    done
}

# Each invocation authenticates a new SMB session. Never reuse a pre-transfer token.
smb() {
    smbclient "//127.0.0.1/A-$2" -A "/root/$1.auth" --use-kerberos=off -c "$3"
}

start_domain() {
    samba -D
    for attempt in {1..45}; do
        if smb jo.park P1 ls >/tmp/ready.log 2>&1; then return 0; fi
        sleep 1
    done
    cat /tmp/ready.log >&2
    tail -n 15 /var/log/samba/log.samba >&2 || true
    fail "The control account cannot reach A-P1."
}

read_marker() {
    local account=$1 platoon=$2 dest
    dest=$(mktemp)
    smb "$account" "$platoon" "get marker.txt $dest"
    [[ $(cat "$dest") == "$platoon" ]] || fail "Unexpected marker on A-$platoon"
    rm "$dest"
    printf 'PASS %-10s read   A-%s  allowed (%s)\n' "$account" "$platoon" "$platoon"
}

denied() {
    local account=$1 platoon=$2 action=$3 result cmd
    case "$action" in
        read)  cmd="get marker.txt /tmp/forbidden.txt" ;;
        write) cmd="put /etc/hostname probe.txt" ;;
    esac
    if result=$(smb "$account" "$platoon" "$cmd" 2>&1); then
        fail "$account could $action A-$platoon"
    fi
    [[ $result == *NT_STATUS_ACCESS_DENIED* ]] || fail "$account $action A-$platoon: $result"
    printf 'PASS %-10s %-6s A-%s  NT_STATUS_ACCESS_DENIED\n' "$account" "$action" "$platoon"
}

check_user() {
    read_marker "$1" "$2"
    denied "$1" "$2" write
    denied "$1" "$3" read
}

run_transfer() {
    echo "Before transfer"
    check_user alex.reed P1 P2
    check_user jo.park P1 P2

    echo "Moving the account alone leaves access unchanged"
    samba-tool user move alex.reed "$p2"
    samba-tool ou listobjects "$p2" | grep -iF 'CN=alex.reed'
    read_marker alex.reed P1
    denied alex.reed P2 read

    echo "Remove the old role before granting the new one"
    samba-tool group removemembers GG_A_P1 alex.reed
    denied alex.reed P1 read
    denied alex.reed P2 read
    samba-tool group addmembers GG_A_P2 alex.reed

    echo "After transfer"
    check_user alex.reed P2 P1
    check_user jo.park P1 P2
}

{
    install_domain
    create_directory
    start_domain
    run_transfer
} </dev/null
