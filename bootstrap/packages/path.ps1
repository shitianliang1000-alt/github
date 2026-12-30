# Puts a folder into the PATH of the person who installs Osumium, or takes it out
# again. windows.nsi runs it: what an installer can do by itself ends after
# 1024 characters, and PATH is often longer.
#
#     path.ps1 add FOLDER
#     path.ps1 remove FOLDER

param([string]$what, [string]$folder)

$ErrorActionPreference = 'Stop'
$key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Environment')
# As it is written, with names such as %USERPROFILE% in it.
$old = [string]$key.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
$parts = @($old -split ';' | Where-Object { $_ })
$there = @($parts | Where-Object { [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') -eq $folder })
if ($what -eq 'add') {
    if ($there.Count -eq 0) { $parts += $folder }
} else {
    $parts = @($parts | Where-Object { $there -notcontains $_ })
}
$new = $parts -join ';'
if ($new -eq ($old.Trim(';'))) { exit 0 }
if ($new) {
    $key.SetValue('Path', $new, [Microsoft.Win32.RegistryValueKind]::ExpandString)
} else {
    $key.DeleteValue('Path', $false)
}
