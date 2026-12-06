param(
    [Parameter(Mandatory=$true)][string]$ArtifactDir,
    [Parameter(Mandatory=$true)][string]$TestDir,
    [switch]$BrowserCheck
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$artifact = @(Get-ChildItem -LiteralPath $ArtifactDir -Filter '*.nvda-addon')
if ($artifact.Count -ne 1 -or (Test-Path $TestDir)) {
    throw 'Supply one add-on artifact and a fresh test directory.'
}
$record = Get-Content (Join-Path $ArtifactDir 'build-record.txt')
$hash = (Get-FileHash $artifact[0].FullName -Algorithm SHA256).Hash
if ($record -notcontains "SHA256 $hash") { throw 'The add-on hash does not match its build record.' }

New-Item -ItemType Directory $TestDir | Out-Null
$installer = Join-Path $TestDir 'nvda_2026.1.exe'
$portable = Join-Path $TestDir 'portable'
$profile = Join-Path $TestDir 'profile'
$log = Join-Path $TestDir 'nvda.log'
Invoke-WebRequest 'https://download.nvaccess.org/releases/2026.1/nvda_2026.1.exe' -OutFile $installer
if ((Get-AuthenticodeSignature $installer).Status -ne 'Valid') {
    throw 'Windows did not validate the official NVDA installer signature.'
}
$setup = Start-Process $installer -ArgumentList '--create-portable-silent', "--portable-path=`"$portable`"" -PassThru -Wait
$nvda = Join-Path $portable 'nvda.exe'
if ($setup.ExitCode -ne 0 -or -not (Test-Path $nvda)) {
    throw "NVDA portable creation failed with exit code $($setup.ExitCode)."
}

# Stage only the checked candidate and the verification plugin in a disposable NVDA profile.
$addon = Join-Path $profile 'addons/MathCAT'
$tester = Join-Path $profile 'addons/UzbekRuntimeCheck'
$plugin = Join-Path $tester 'globalPlugins'
New-Item -ItemType Directory $addon, $plugin | Out-Null
[System.IO.Compression.ZipFile]::ExtractToDirectory($artifact[0].FullName, $addon)
Copy-Item "$PSScriptRoot/check-runtime.py" (Join-Path $plugin 'uzbekRuntimeCheck.py')
@'
name = UzbekRuntimeCheck
summary = "Uzbek MathCAT CI verification"
description = "Checks which MathCAT provider NVDA loaded in this disposable profile."
author = "MathCAT CI"
version = 1.0.0
minimumNVDAVersion = 2026.1
lastTestedNVDAVersion = 2026.1
'@ | Set-Content (Join-Path $tester 'manifest.ini')

@'
[update]
    autoCheck = False
'@ | Set-Content (Join-Path $profile 'nvda.ini')

$result = Join-Path $profile 'uzbek-runtime.json'
if ($BrowserCheck) { $env:MATHCAT_BROWSER_CHECK = "1" }
$process = Start-Process $nvda -ArgumentList '--minimal', '--no-sr-flag', '--debug-logging', "--config-path=`"$profile`"", "--log-file=`"$log`"" -PassThru
try {
    $deadline = (Get-Date).AddSeconds(50)
    while (-not (Test-Path $result) -and -not $process.HasExited -and (Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 1
    }
    if (-not (Test-Path $result)) {
        if (Test-Path $log) { Get-Content $log -Tail 50 }
        throw 'Portable NVDA did not produce a provider check result.'
    }
    $payload = Get-Content $result -Raw | ConvertFrom-Json
    Get-Content $result
    if (-not $payload.passed) { throw 'Portable NVDA did not pass the provider check.' }
    if ($BrowserCheck) { & "$PSScriptRoot/test-browser.ps1" -Profile $profile }
} finally {
    if (-not $process.HasExited) {
        Start-Process $nvda -ArgumentList '-q' -Wait
    }
}
