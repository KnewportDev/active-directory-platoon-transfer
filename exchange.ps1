#Requires -Version 7.2
# Offline only. Check normalized, unquoted grants for the two lab mailboxes.
# Include every delegate and each permission separately, excluding mailbox SELF.
param([ValidateNotNullOrEmpty()][string]$CsvPath)
$ErrorActionPreference = 'Stop'

function Test-MailboxGrants([string[]]$Lines) {
    if ($Lines.Count -ne 3 -or $Lines[0] -ne 'Mailbox,Delegate,Permission') {
        return $false
    }
    # Exact grants, in either order. No other delegate or send right is needed.
    $expected = @{
        'ridge-a-p1' = 'jo.park'
        'ridge-a-p2' = 'alex.reed'
    }
    foreach ($line in $Lines[1..2]) {
        $fields = $line.Split(',')
        if ($fields.Count -ne 3) { return $false }
        $box, $delegate, $permission = $fields
        if (!$expected.ContainsKey($box) -or $expected[$box] -ne $delegate -or
            $permission -ne 'FullAccess') { return $false }
        $expected.Remove($box)
    }
    return $expected.Count -eq 0
}

if ($PSBoundParameters.ContainsKey('CsvPath')) {
    $lines = @(Get-Content -LiteralPath $CsvPath)
    if (!(Test-MailboxGrants $lines)) { throw 'Unexpected or incomplete mailbox grants.' }
    Write-Output 'PASS  Alex has P2 only. Jo has P1 only. Neither has sending rights in this file.'
    return
}

# Fictional exports. Fail the job if an unsafe change is accepted.
$header = 'Mailbox,Delegate,Permission'
$jo = 'ridge-a-p1,jo.park,FullAccess'
$alex = 'ridge-a-p2,alex.reed,FullAccess'
$valid = @($header, $jo, $alex)
function Assert-Case([string]$Name, [string[]]$Lines, [bool]$Accept = $false) {
    if ((Test-MailboxGrants $Lines) -ne $Accept) { throw "Unexpected decision for $Name" }
    $decision = if ($Accept) { 'accepted' } else { 'rejected' }
    Write-Output "PASS  $decision  $Name"
}

Assert-Case 'correct transfer' $valid $true
Assert-Case 'same grants in reverse order' @($header, $alex, $jo) $true
Assert-Case 'old access retained' ($valid + 'ridge-a-p1,alex.reed,FullAccess')
Assert-Case 'new access missing' @($header, $jo)
Assert-Case 'Jo also has P2' ($valid + 'ridge-a-p2,jo.park,FullAccess')
Assert-Case 'Send As instead of Full Access' @($header, $jo, 'ridge-a-p2,alex.reed,SendAs')
Assert-Case 'Send on Behalf granted' ($valid + 'ridge-a-p2,alex.reed,SendOnBehalf')
Assert-Case 'wrong delegate' @($header, $jo, 'ridge-a-p2,jo.park,FullAccess')
Assert-Case 'duplicate grant' @($header, $alex, $alex)
Assert-Case 'extra field' @($header, $jo, "$alex,SendAs")
Write-Output '10 offline mailbox checks passed.'
