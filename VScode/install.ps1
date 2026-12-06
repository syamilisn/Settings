$ErrorActionPreference = 'Stop'

$settingsSource = Join-Path $PSScriptRoot 'settings.json'
$manifestPath = Join-Path $PSScriptRoot 'extensions.txt'
$watcherScript = Join-Path $PSScriptRoot 'watch-extensions.ps1'
$userSettingsDirectory = Join-Path $env:APPDATA 'Code\User'
$userSettings = Join-Path $userSettingsDirectory 'settings.json'
$taskName = 'Settings-Track-VSCode-Extensions'
$backupPath = $null

if (-not (Test-Path $settingsSource -PathType Leaf)) {
    throw "Settings file was not found: $settingsSource"
}
if (-not (Test-Path $manifestPath -PathType Leaf)) {
    throw "Extension list was not found: $manifestPath"
}
if (-not (Test-Path $watcherScript -PathType Leaf)) {
    throw "Extension watcher was not found: $watcherScript"
}

$codeCommand = Get-Command code -ErrorAction Stop
[System.IO.Directory]::CreateDirectory($userSettingsDirectory) | Out-Null

$settingsMatch = $false
if (Test-Path $userSettings -PathType Leaf) {
    $settingsMatch = [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($userSettings)) -ceq
        [Convert]::ToBase64String([System.IO.File]::ReadAllBytes($settingsSource))
    if (-not $settingsMatch) {
        $backupPath = '{0}.backup-{1}' -f $userSettings, (Get-Date -Format 'yyyyMMdd-HHmmss')
        Copy-Item -LiteralPath $userSettings -Destination $backupPath
    }
}
if (-not $settingsMatch) {
    Copy-Item -LiteralPath $settingsSource -Destination $userSettings -Force
}

$extensions = @(
    Get-Content -LiteralPath $manifestPath |
        ForEach-Object { $_.Trim() } |
        Where-Object { $_ -and -not $_.StartsWith('#') } |
        Sort-Object -Unique
)
foreach ($extensionId in $extensions) {
    if ($extensionId -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$') {
        throw "Invalid VS Code extension ID in the manifest: $extensionId"
    }

    & $codeCommand.Source --install-extension $extensionId
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to install VS Code extension '$extensionId' (exit code $LASTEXITCODE)."
    }
}

$principalName = '{0}\{1}' -f $env:USERDOMAIN, $env:USERNAME
$action = New-ScheduledTaskAction `
    -Execute (Join-Path $PSHOME 'powershell.exe') `
    -Argument ('-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}"' -f $watcherScript)
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $principalName
$principal = New-ScheduledTaskPrincipal -UserId $principalName -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet `
    -MultipleInstances IgnoreNew `
    -StartWhenAvailable `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) `
    -RestartCount 3 `
    -RestartInterval (New-TimeSpan -Minutes 1)

Register-ScheduledTask `
    -TaskName $taskName `
    -Action $action `
    -Trigger $trigger `
    -Principal $principal `
    -Settings $settings `
    -Description 'Keep the Settings repository VS Code extension list in sync.' `
    -Force | Out-Null
Start-ScheduledTask -TaskName $taskName

Write-Output "Applied repository settings from $settingsSource"
if ($backupPath) {
    Write-Output "Previous settings backed up to $backupPath"
}
Write-Output "Installed $($extensions.Count) extensions from the repository manifest."
Write-Output "Started the $taskName scheduled task."
