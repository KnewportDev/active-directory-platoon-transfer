# Access checks • December 19, 2026

[GitHub Actions run 3](https://github.com/KnewportDev/active-directory-platoon-transfer/actions/runs/50511329151) · [Source at 447c1f8](https://github.com/KnewportDev/active-directory-platoon-transfer/tree/447c1f8865fb6d9fee48e67796a2191768a4dde8)

These excerpts keep the account names, access decisions and check order from the job logs. Runner timestamps, setup messages and temporary paths are omitted. All identities and resources are fictional.

## Samba AD and SMB

[Directory job](https://github.com/KnewportDev/active-directory-platoon-transfer/actions/runs/50511329151/job/155856084808) · Samba 4.17.12 on Debian · 16 checks

```text
Before transfer
PASS alex.reed  read   A-P1  allowed (P1)
PASS alex.reed  write  A-P1  NT_STATUS_ACCESS_DENIED
PASS alex.reed  read   A-P2  NT_STATUS_ACCESS_DENIED
PASS jo.park    read   A-P1  allowed (P1)
PASS jo.park    write  A-P1  NT_STATUS_ACCESS_DENIED
PASS jo.park    read   A-P2  NT_STATUS_ACCESS_DENIED
Moving the account alone leaves access unchanged
Moved user "alex.reed" into "OU=2nd Platoon,OU=Alpha Company,OU=42nd Battalion,OU=Fort Ridgeline,DC=ridge,DC=test"
PASS alex.reed  read   A-P1  allowed (P1)
PASS alex.reed  read   A-P2  NT_STATUS_ACCESS_DENIED
Remove the old role before granting the new one
Removed members from group GG_A_P1
PASS alex.reed  read   A-P1  NT_STATUS_ACCESS_DENIED
PASS alex.reed  read   A-P2  NT_STATUS_ACCESS_DENIED
After transfer
PASS alex.reed  read   A-P2  allowed (P2)
PASS alex.reed  write  A-P2  NT_STATUS_ACCESS_DENIED
PASS alex.reed  read   A-P1  NT_STATUS_ACCESS_DENIED
PASS jo.park    read   A-P1  allowed (P1)
PASS jo.park    write  A-P1  NT_STATUS_ACCESS_DENIED
PASS jo.park    read   A-P2  NT_STATUS_ACCESS_DENIED
```

## Windows Server 2022

[Windows job](https://github.com/KnewportDev/active-directory-platoon-transfer/actions/runs/50511329151/job/155856084456) · Build 20348 · 24 checks

This job uses the equivalent local reader groups on a separate Windows host. Each line covers a good read, a rejected write and a rejected cross-platoon read.

```text
Before | alex.reed | NTFS
  PASS  P1 read allowed, P1 write denied, P2 read denied
Before | alex.reed | SMB
  PASS  P1 read allowed, P1 write denied, P2 read denied
Before | jo.park | NTFS
  PASS  P1 read allowed, P1 write denied, P2 read denied
Before | jo.park | SMB
  PASS  P1 read allowed, P1 write denied, P2 read denied
After | alex.reed | NTFS
  PASS  P2 read allowed, P2 write denied, P1 read denied
After | alex.reed | SMB
  PASS  P2 read allowed, P2 write denied, P1 read denied
After | jo.park | NTFS
  PASS  P1 read allowed, P1 write denied, P2 read denied
After | jo.park | SMB
  PASS  P1 read allowed, P1 write denied, P2 read denied
24 file checks passed.
```

## Opening shared inboxes

[Mail job](https://github.com/KnewportDev/active-directory-platoon-transfer/actions/runs/50511329151/job/155856084721) · Dovecot 2.3.19.1 · 8 checks

Each login used the account's own credentials. Both names remained visible. The script verified IMAP rights, opened the assigned inbox and read a unique message. A rejected open had to return `NO [NOPERM]`.

```text
Before transfer
PASS alex.reed Shared/ridge-a-p1 opened and read the correct marker
PASS alex.reed Shared/ridge-a-p2 open denied [NOPERM]
PASS jo.park Shared/ridge-a-p1 opened and read the correct marker
PASS jo.park Shared/ridge-a-p2 open denied [NOPERM]
After transfer
PASS alex.reed Shared/ridge-a-p2 opened and read the correct marker
PASS alex.reed Shared/ridge-a-p1 open denied [NOPERM]
PASS jo.park Shared/ridge-a-p1 opened and read the correct marker
PASS jo.park Shared/ridge-a-p2 open denied [NOPERM]
```

## Exchange delegation rules

The Windows job ran ten cases against fictional permission records in PowerShell. These are decisions about the supplied rows. They do not establish an Outlook session.

```text
PASS  accepted  correct transfer
PASS  accepted  same grants in reverse order
PASS  rejected  old access retained
PASS  rejected  new access missing
PASS  rejected  Jo also has P2
PASS  rejected  Send As instead of Full Access
PASS  rejected  Send on Behalf granted
PASS  rejected  wrong delegate
PASS  rejected  duplicate grant
PASS  rejected  extra field
10 offline mailbox checks passed.
```
