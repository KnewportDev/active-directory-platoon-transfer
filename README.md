# Active Directory lab · A platoon transfer

**The old folder still opened.** Alex Reed had moved from 1st to 2nd Platoon in Active Directory, but the account could still read 1st Platoon's files. Moving the account changed where it appeared in the directory. The old security group still granted access.

The ticket was to give Alex read access to 2nd Platoon's files, revoke Alex's access to the old files and switch the shared inbox for desk duty. Jo Park stayed in 1st Platoon. Both are regular users. Fort Ridgeline, the units, accounts and records are fictional.

## What happened at each step

I opened a known file called `marker.txt` through a fresh SMB session for each check. Its contents identify the platoon. A missing file, bad password or offline server would fail the check. Only an explicit access denial counts as a successful block.

| Alex's account | Read 1st Platoon | Read 2nd Platoon |
| --- | --- | --- |
| Before the move | Allowed | Denied |
| Moved to the new organizational unit (OU) | Allowed | Denied |
| Old role removed | Denied | Denied |
| New role added | Denied | Allowed |

Alex couldn't write to the new folder. Jo could still read the old file and couldn't open the new one. That last check matters. Without Jo, a broken share could look like a successful transfer.

[See the recorded results](results.md) · [Open the GitHub Actions run](https://github.com/KnewportDev/active-directory-platoon-transfer/actions/runs/50511329151)

## Directory and permissions

The domain is `ridge.test`. Under **Fort Ridgeline → 42nd Battalion → Alpha Company**, each platoon has its own OU. Both accounts started in **1st Platoon**. Only Alex moved to **2nd Platoon**. A separate **Groups** OU sits directly under Fort Ridgeline.

Each account belongs to a global security group for its role. The role belongs to a domain-local security group that grants access to the share. The transfer changes Alex's role membership without touching the folder permissions or Jo's account.

| Platoon | Global role | Domain-local readers | Share |
| --- | --- | --- | --- |
| 1st | `GG_A_P1` | `DL_A_P1_R` | `A-P1` |
| 2nd | `GG_A_P2` | `DL_A_P2_R` | `A-P2` |

**[Samba AD and SMB](domain.sh)** ran in an isolated Debian container. Each read-only share admits its reader group, including nested members. The script moved Alex's account, then removed the old role before granting the new one. All 16 checks passed.

**[Windows Server 2022](windows.ps1)** repeated the file checks on a separate host using local reader groups with direct membership. Each group had **Read** on its SMB share and **Read & execute** on the corresponding NTFS folder, subfolders and files. Inherited entries were removed at the folder root. Administrators and SYSTEM retained NTFS Full Control. The script used fresh non-admin logons and checked local paths and `\\localhost` shares separately. All 24 checks passed.

## Shared mailbox

**[Shared inbox access](mail.sh)** ran on a separate Dovecot server over IMAP. After the move, Alex opened `ridge-a-p2` and read its marker message. Opening `ridge-a-p1` returned `NO [NOPERM]`. Jo opened `ridge-a-p1` and was denied access to `ridge-a-p2`. [All eight inbox checks](results.md#opening-shared-inboxes) used fresh logins.

**Exchange and Outlook.** Alex's desk duty includes sorting messages. The [Exchange Online and Outlook guide](exchange.md) shows how to remove the old mailbox delegation, grant Full Access on the new inbox and check both accounts in Outlook. Neither account needs permission to send as the platoon. The [PowerShell check](exchange.ps1) passed ten offline cases using fictional Exchange permission lists.

## Repeat the checks

Run **Platoon transfer** from [Actions](https://github.com/KnewportDev/active-directory-platoon-transfer/actions/workflows/access.yml) in a copy of this repository. The [workflow](.github/workflows/access.yml) creates disposable environments with no production connections. The Windows script is restricted to a GitHub-hosted Windows Server 2022 runner.

To repeat just the domain exercise from the repository root on a Docker host, run the following command. It publishes no ports and mounts no host files.

```sh
docker run --rm --hostname dc1 --add-host dc1.ridge.test:127.0.0.1 \
  -i debian:bookworm-slim bash -s < domain.sh
```

For the independent mail exercise, run `docker run --rm --hostname mail -i debian:bookworm-slim bash -s < mail.sh`. Mail stays on the container's loopback interface.

## If the transfer was entered by mistake

Confirm the correct assignment, remove the new role, restore the approved prior role and OU, then reconcile the mailbox separately. Repeat both users' checks with fresh sign-ins before closing the ticket.

[Microsoft's guide to Active Directory security groups](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/manage/understand-security-groups)
