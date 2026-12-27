param([string]$Name)

if ([string]::IsNullOrWhiteSpace($Name)) {
    [Console]::Error.WriteLine('A name is needed. Example: ./hail.ps1 -Name Ada')
    exit 1
}

"Hello, $Name!"
