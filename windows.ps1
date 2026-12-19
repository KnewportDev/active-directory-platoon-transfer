#Requires -Version 7.2
#Requires -RunAsAdministrator
# Temporary accounts and shares belong on the disposable Windows job only.
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or
    $env:RUNNER_OS -ne 'Windows' -or [Environment]::OSVersion.Version.Build -ne 20348) {
    throw 'Use a fresh GitHub-hosted windows-2022 runner.'
}

# A fresh interactive logon picks up new group membership. Keep all file I/O
# inside that token so the administrator running setup cannot satisfy a check.
Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Principal;
using Microsoft.Win32.SafeHandles;

public static class FileCheck {
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool LogonUser(string user, string domain, string password,
        int logonType, int provider, out SafeAccessTokenHandle token);

    static void ExpectDenied(Action operation, string label) {
        try { operation(); }
        catch (UnauthorizedAccessException e) when (e.HResult == unchecked((int)0x80070005)) {
            return;
        }
        throw new InvalidOperationException("Unexpected access: " + label);
    }

    public static void Verify(string user, string password, string root, string platoon) {
        const int Interactive = 2;
        string computer = Environment.MachineName;
        if (!LogonUser(user, computer, password, Interactive, 0, out var token))
            throw new Win32Exception(Marshal.GetLastWin32Error());

        using (token) {
            WindowsIdentity.RunImpersonated(token, () => {
                using var identity = WindowsIdentity.GetCurrent();
                var account = new WindowsPrincipal(identity);
                if (!identity.Name.Equals(computer + @"\" + user, StringComparison.OrdinalIgnoreCase)
                    || account.IsInRole(WindowsBuiltInRole.Administrator))
                    throw new InvalidOperationException("Expected an ordinary user: " + user);

                string other = platoon == "P1" ? "P2" : "P1";
                string ownFile = Path.Combine(root, "A-" + platoon, "marker.txt");
                string otherFile = Path.Combine(root, "A-" + other, "marker.txt");
                if (File.ReadAllText(ownFile).Trim() != platoon)
                    throw new InvalidDataException("Wrong marker: " + ownFile);
                // Request a write handle without changing the file.
                ExpectDenied(() => File.Open(ownFile, FileMode.Open, FileAccess.Write).Dispose(),
                             "write " + ownFile);
                ExpectDenied(() => File.ReadAllText(otherFile), "read " + otherFile);
            });
        }
    }
}
'@

$root = Join-Path $env:RUNNER_TEMP ('transfer-' + [guid]::NewGuid())
$users = @{}
$passwords = @{}
$groups = @{}
$shares = @()

function Test-Assignment([string]$Phase, [string]$User, [string]$Platoon) {
    $other = if ($Platoon -eq 'P1') { 'P2' } else { 'P1' }
    foreach ($path in @($root, '\\localhost')) {
        $kind = if ($path -eq $root) { 'NTFS' } else { 'SMB' }
        Write-Output "$Phase | $User | $kind"
        [FileCheck]::Verify($User, $passwords[$User], $path, $Platoon)
        Write-Output "  PASS  $Platoon read allowed, $Platoon write denied, $other read denied"
    }
}

try {
    Start-Service LanmanServer
    New-Item -ItemType Directory -Path $root | Out-Null
    foreach ($platoon in 'P1', 'P2') {
        $share = "A-$platoon"
        $folder = Join-Path $root $share
        $groups[$platoon] = New-LocalGroup -Name "DL_A_$($platoon)_R"
        $reader = "$env:COMPUTERNAME\$($groups[$platoon].Name)"
        New-Item -ItemType Directory -Path $folder | Out-Null
        $acl = Get-Acl -LiteralPath $folder
        $acl.SetAccessRuleProtection($true, $false)
        foreach ($name in 'BUILTIN\Administrators', 'NT AUTHORITY\SYSTEM', $reader) {
            $rights = if ($name -eq $reader) { 'ReadAndExecute' } else { 'FullControl' }
            $acl.AddAccessRule([System.Security.AccessControl.FileSystemAccessRule]::new(
                $name, $rights, 'ContainerInherit, ObjectInherit', 'None', 'Allow'))
        }
        Set-Acl -LiteralPath $folder -AclObject $acl
        Set-Content -LiteralPath (Join-Path $folder 'marker.txt') -Value $platoon
        New-SmbShare -Name $share -Path $folder -ReadAccess $reader -CachingMode None | Out-Null
        $shares += $share
    }

    # Standalone Windows uses local access groups directly. The separate
    # directory job tests nesting global roles into domain-local groups.
    foreach ($name in 'alex.reed', 'jo.park') {
        $random = [System.Security.Cryptography.RandomNumberGenerator]::GetBytes(24)
        $passwords[$name] = [Convert]::ToBase64String($random) + 'Aa9!'
        $secret = ConvertTo-SecureString $passwords[$name] -AsPlainText -Force
        $users[$name] = New-LocalUser -Name $name -Password $secret
        if ($users[$name].SID.Value -notin (Get-LocalGroupMember -Group 'Users').SID.Value) {
            Add-LocalGroupMember -Group 'Users' -Member $users[$name]
        }
        Add-LocalGroupMember -Group $groups.P1 -Member $users[$name]
    }

    Test-Assignment 'Before' 'alex.reed' 'P1'
    Test-Assignment 'Before' 'jo.park' 'P1'
    Remove-LocalGroupMember -Group $groups.P1 -Member $users['alex.reed']
    Add-LocalGroupMember -Group $groups.P2 -Member $users['alex.reed']
    Test-Assignment 'After' 'alex.reed' 'P2'
    Test-Assignment 'After' 'jo.park' 'P1'
    Write-Output '24 file checks passed.'
}
finally {
    $passwords.Clear()
    foreach ($share in $shares) { Remove-SmbShare -Name $share -Force -ErrorAction Continue }
    foreach ($user in $users.Values) { Remove-LocalUser -SID $user.SID -ErrorAction Continue }
    foreach ($group in $groups.Values) { Remove-LocalGroup -SID $group.SID -ErrorAction Continue }
    if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
