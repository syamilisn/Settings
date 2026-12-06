$ErrorActionPreference = 'Stop'

$extensionsPath = Join-Path $HOME '.vscode\extensions'
$userSettingsPath = Join-Path $env:APPDATA 'Code\User\settings.json'
$repoSettingsPath = Join-Path $PSScriptRoot 'settings.json'
$manifestPath = Join-Path $PSScriptRoot 'extensions.txt'
$logDirectory = Join-Path $env:LOCALAPPDATA 'Settings-VScode'
$logPath = Join-Path $logDirectory 'watcher.log'

function Write-WatcherLog {
    param([string]$Message)

    [System.IO.Directory]::CreateDirectory($logDirectory) | Out-Null
    $entry = '{0:u} {1}{2}' -f [DateTime]::UtcNow, $Message, [Environment]::NewLine
    [System.IO.File]::AppendAllText($logPath, $entry)
}

function Sync-Settings {
    if (-not (Test-Path $userSettingsPath -PathType Leaf)) {
        throw "VS Code user settings were not found: $userSettingsPath"
    }

    $userSettings = [System.IO.File]::ReadAllBytes($userSettingsPath)
    $repoSettings = [System.IO.File]::ReadAllBytes($repoSettingsPath)
    if ([Convert]::ToBase64String($userSettings) -cne [Convert]::ToBase64String($repoSettings)) {
        [System.IO.File]::WriteAllBytes($repoSettingsPath, $userSettings)
        Write-WatcherLog 'Updated settings.json from the active VS Code profile.'
    }
}

function Sync-ExtensionList {
    $codeCommand = Get-Command code -ErrorAction Stop
    $output = @(& $codeCommand.Source --list-extensions 2>&1)
    if ($LASTEXITCODE -ne 0) {
        throw "The VS Code CLI failed to list extensions: $($output -join ' ')"
    }

    $extensions = @(
        $output |
            ForEach-Object { $_.ToString().Trim() } |
            Where-Object { $_ } |
            Sort-Object -Unique
    )
    $content = if ($extensions.Count -gt 0) {
        [string]::Join([Environment]::NewLine, [string[]]$extensions) + [Environment]::NewLine
    } else {
        ''
    }

    $current = if (Test-Path $manifestPath) {
        [System.IO.File]::ReadAllText($manifestPath)
    } else {
        $null
    }

    if ($current -cne $content) {
        [System.IO.File]::WriteAllText(
            $manifestPath,
            $content,
            [System.Text.UTF8Encoding]::new($false)
        )
        Write-WatcherLog "Updated extension list ($($extensions.Count) extensions)."
    }
}

if (-not (Test-Path $extensionsPath)) {
    throw "VS Code extensions directory was not found: $extensionsPath"
}
if (-not (Test-Path $userSettingsPath -PathType Leaf)) {
    throw "VS Code user settings were not found: $userSettingsPath"
}

Write-WatcherLog 'Settings and extension watcher started.'
$lastSettingsWrite = [System.IO.File]::GetLastWriteTimeUtc($userSettingsPath)
$userSettings = [System.IO.File]::ReadAllBytes($userSettingsPath)
$repoSettings = [System.IO.File]::ReadAllBytes($repoSettingsPath)
if ([Convert]::ToBase64String($userSettings) -cne [Convert]::ToBase64String($repoSettings)) {
    Write-WatcherLog 'Repository and active settings differ. Run install.ps1 to apply repository settings; neither file was changed.'
}
$nextExtensionSync = [DateTime]::MinValue
while ($true) {
    try {
        $currentSettingsWrite = [System.IO.File]::GetLastWriteTimeUtc($userSettingsPath)
        if ($currentSettingsWrite -ne $lastSettingsWrite) {
            Sync-Settings
            $lastSettingsWrite = $currentSettingsWrite
        }
        if ([DateTime]::Now -ge $nextExtensionSync) {
            Sync-ExtensionList
            $nextExtensionSync = [DateTime]::Now.AddMinutes(5)
        }
    } catch {
        Write-WatcherLog "Sync failed: $($_.Exception.Message)"
    }

    Start-Sleep -Seconds 5
}
