# Switching the shared inbox in Outlook

Alex handles incoming requests for the platoon. That duty includes filing messages, so the ticket calls for **Full Access** to the new shared mailbox. It allows Alex to change and delete items. It doesn't include sending as the mailbox or on its behalf.

File access and mail access have separate owners. Changing the file group leaves any direct Exchange delegation in place.

## Exchange Online procedure

Use a dedicated lab tenant with two licensed test users and two shared mailboxes visible in the address book. The names below are fictional aliases. Match each alias to the intended object in the lab before any change. Sign in to Exchange Online PowerShell with a separate authorized administrator.

| Delegate | Before | After |
| --- | --- | --- |
| `alex.reed` | `ridge-a-p1` | `ridge-a-p2` |
| `jo.park` | `ridge-a-p1` | `ridge-a-p1` |

Record both mailboxes' permissions before and after the change. Check for inherited or group-based access as well as direct entries. Resolve groups to their members before deciding that a user lost access.

```powershell
foreach ($box in 'ridge-a-p1', 'ridge-a-p2') {
    Get-EXOMailboxPermission -Identity $box |
        Select-Object User, AccessRights, Deny, IsInherited
    Get-EXORecipientPermission -Identity $box |
        Select-Object Trustee, AccessRights
    Get-Mailbox -Identity $box |
        Select-Object PrimarySmtpAddress, RecipientTypeDetails, GrantSendOnBehalfTo
}
```

For the direct grants in this lab, remove the old delegation first. Check that it is gone before adding the new one. Stop if the starting grants differ from the ticket.

```powershell
Remove-MailboxPermission -Identity ridge-a-p1 -User alex.reed -AccessRights FullAccess -InheritanceType All -ErrorAction Stop
Get-EXOMailboxPermission -Identity ridge-a-p1 -User alex.reed
```

Once the old grant is clear, add only the new delegation. Leave auto-mapping off so the user opens the named mailbox deliberately.

```powershell
Add-MailboxPermission -Identity ridge-a-p2 -User alex.reed -AccessRights FullAccess -InheritanceType All -AutoMapping $false -ErrorAction Stop
Get-EXOMailboxPermission -Identity ridge-a-p2 -User alex.reed
```

## How to verify in Outlook on the web

Place a distinct, fictional message in each inbox, for example **P1 desk check** and **P2 desk check**. After permissions propagate, sign in as each regular user in a fresh session. From the account menu, choose **Open another mailbox**. Enter the shared mailbox address and open the message.

| Account | Expected in 1st Platoon | Expected in 2nd Platoon |
| --- | --- | --- |
| Alex | Access denied | Open **P2 desk check** |
| Jo | Open **P1 desk check** | Access denied |

A missing shortcut or a search miss is inconclusive. Check the address and try opening it directly. If both accounts fail on the same inbox, verify the mailbox is available before interpreting any denial. If Alex can still open the old one, review direct grants, group membership and folder permissions. Record the account, mailbox, time and actual outcome before closing the ticket.

## What the automated check covers

[PowerShell](exchange.ps1) checked ten fictional permission lists. It accepted the two correct orderings and rejected eight errors, including a leftover grant and sending rights. [See the recorded decisions](results.md#exchange-delegation-rules). This checks permission data offline. The Outlook steps above are a procedure for a separate Exchange tenant.

To repeat the cases, run `pwsh -File ./exchange.ps1`. To check a specific list, use `pwsh -File ./exchange.ps1 -CsvPath ./grants.csv`. Supply the complete set of lab delegates for both inboxes, one permission per line, with groups resolved and the mailbox's own SELF entry excluded. The checker uses this simple unquoted format and cannot detect omitted rows.

```csv
Mailbox,Delegate,Permission
ridge-a-p1,jo.park,FullAccess
ridge-a-p2,alex.reed,FullAccess
```

[Microsoft Exchange permissions](https://learn.microsoft.com/en-us/exchange/recipients-in-exchange-online/manage-permissions-for-recipients) · [Opening a shared mailbox in Outlook](https://support.microsoft.com/en-us/outlook/sharing/open-and-use-a-shared-mailbox-in-outlook)
