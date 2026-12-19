#!/usr/bin/env bash
# Two shared Maildirs in a disposable container. No SMTP or external accounts.
set -euo pipefail
[[ -f /.dockerenv && $HOSTNAME == mail && $EUID == 0 && ! -e /etc/dovecot ]] || {
    echo 'Use an empty mail container with no host mounts.' >&2
    exit 1
}
export DEBIAN_FRONTEND=noninteractive
apt-get -qq update </dev/null
apt-get -qq install -y --no-install-recommends dovecot-imapd python3 </dev/null >/dev/null
dovecot --version

cat >/etc/dovecot/ridge.conf <<'CONF'
protocols = imap
listen = 127.0.0.1
ssl = no
log_path = /dev/stderr
passdb {
  driver = passwd-file
  args = /etc/dovecot/ridge.users
}
userdb {
  driver = static
  args = uid=5000 gid=5000 home=/srv/mail/%u
}
mail_location = maildir:~/Maildir
namespace inbox {
  type = private
  separator = /
  inbox = yes
}
namespace platoons {
  type = public
  separator = /
  prefix = Shared/
  location = maildir:/srv/mail/shared
  subscriptions = no
}
protocol imap {
  mail_plugins = acl imap_acl
}
plugin {
  acl = vfile
}
CONF

python3 -u - <<'PY'
import hashlib
import imaplib
import secrets
import subprocess
from pathlib import Path

alex, jo = 'alex.reed', 'jo.park'
p1, p2 = 'ridge-a-p1', 'ridge-a-p2'
root = Path('/srv/mail')
credentials = {user: secrets.token_hex(32) for user in (alex, jo)}
with Path('/etc/dovecot/ridge.users').open('w') as file:
    for user, password in credentials.items():
        (root / user).mkdir(parents=True)
        digest = hashlib.sha512(password.encode()).hexdigest()
        print(user + ':{SHA512.HEX}' + digest, file=file)
subprocess.run(['chown', 'root:dovecot', '/etc/dovecot/ridge.users'], check=True)
Path('/etc/dovecot/ridge.users').chmod(0o640)

folders = {box: root / 'shared' / ('.' + box) for box in (p1, p2)}
for box, folder in folders.items():
    for part in ('new', 'cur', 'tmp'):
        (folder / part).mkdir(parents=True)
    (folder / 'new' / '1700000000.M1P1.mail').write_text(
        f'From: desk@ridge.test\nTo: {box}@ridge.test\nSubject: Handoff\n\nMarker {box}\n')
subprocess.run(['chown', '-R', '5000:5000', str(root)], check=True)


def assign(alex_box):
    # Both names stay visible (lookup). Only the assigned mailbox can be read.
    for box, folder in folders.items():
        acl = ''.join(f'user={user} {"lr" if box == target else "l"}\n'
                      for user, target in ((alex, alex_box), (jo, p1)))
        (folder / 'dovecot-acl').write_text(acl)


def verify(user, expected, other):
    with imaplib.IMAP4('127.0.0.1', timeout=10) as client:
        client.login(user, credentials[user])
        for box in (expected, other):
            name = 'Shared/' + box
            status, reply = client.myrights(name)
            wanted = b'lr' if box == expected else b'l'
            if status != 'OK' or set(reply[0].split()[-1].strip(b'"')) != set(wanted):
                raise RuntimeError(f'{user} unexpected rights for {name}: {reply}')
            status, data = client.select(name, readonly=True)
            if box == other:
                if status != 'NO' or b'[NOPERM]' not in data[0]:
                    raise RuntimeError(f'{user} expected explicit denial: {status} {data}')
                print(f'PASS {user} {name} open denied [NOPERM]')
                continue
            if status != 'OK' or data != [b'1']:
                raise RuntimeError(f'{user} cannot open {name}: {status} {data}')
            status, message = client.fetch('1', '(BODY.PEEK[TEXT])')
            if status != 'OK' or message[0][1].strip() != f'Marker {box}'.encode():
                raise RuntimeError(f'{user} could not read the marker in {name}')
            print(f'PASS {user} {name} opened and read the correct marker')


assign(p1)
subprocess.run(['dovecot', '-c', '/etc/dovecot/ridge.conf'], check=True)
print('Before transfer')
verify(alex, p1, p2)
verify(jo, p1, p2)
print('After transfer')
assign(p2)
verify(alex, p2, p1)
verify(jo, p1, p2)
PY
