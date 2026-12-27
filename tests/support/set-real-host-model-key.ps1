#Requires -Version 7.0

<#
.SYNOPSIS
Stores the key of a real-model walk for your Windows account. Run it yourself, once on each development machine.

.DESCRIPTION
You type or paste the value at a hidden prompt. The script never prints it, logs it or writes it to a file in a repository.
With -WhatIf it asks, and stores nothing.
#>
[CmdletBinding(SupportsShouldProcess)]
param()

$ErrorActionPreference = 'Stop'
$name = 'SPECREW_WALK_ANTHROPIC_API_KEY'
if (-not $IsWindows) { throw 'This script stores the key on Windows only.' }
if ([Console]::IsInputRedirected) { throw 'Run this yourself in a terminal. It takes the value only from its hidden prompt.' }

$typed = Read-Host -Prompt "Value for $name (hidden)" -AsSecureString
# From here the value goes only to .NET methods: PowerShell can log what a cmdlet receives.
$value = [System.Net.NetworkCredential]::new('', $typed).Password.Trim()
if (-not $value) { throw 'Nothing was typed, so nothing was stored.' }
if ($PSCmdlet.ShouldProcess("your Windows account's variable $name", 'store the value')) {
    [Environment]::SetEnvironmentVariable($name, $value, 'User')
    "Stored in your Windows account's environment variables as $name (plain text; new shells see it). To remove it: [Environment]::SetEnvironmentVariable('$name', `$null, 'User')"
}
