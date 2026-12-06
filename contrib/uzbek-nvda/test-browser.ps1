param([Parameter(Mandatory=$true)][string]$Profile)
$ErrorActionPreference = 'Stop'
Add-Type @'
using System.Runtime.InteropServices;
public static class TestKeyboard {
    [DllImport("user32.dll")]
    public static extern uint MapVirtualKey(uint code, uint mapType);
    [DllImport("user32.dll")]
    public static extern void keybd_event(byte key, byte scan, uint flags, System.UIntPtr extra);
}
'@
function Send-TestKeys([byte[]]$Keys) {
    foreach ($key in $Keys) {
        $scan = [TestKeyboard]::MapVirtualKey($key, 4)
        $extended = [uint32][bool]($scan -band 0xff00)
        [TestKeyboard]::keybd_event($key, ($scan -band 0xff), $extended, [UIntPtr]::Zero)
    }
    [array]::Reverse($Keys)
    foreach ($key in $Keys) {
        $scan = [TestKeyboard]::MapVirtualKey($key, 4)
        $extended = [uint32][bool]($scan -band 0xff00)
        [TestKeyboard]::keybd_event($key, ($scan -band 0xff), ($extended -bor 2), [UIntPtr]::Zero)
    }
}
function Wait-BrowserState([string]$Step, [scriptblock]$Predicate) {
    $deadline = (Get-Date).AddSeconds(18)
    do {
        Start-Sleep -Milliseconds 350
        try {
            $state = Get-Content (Join-Path $Profile 'uzbek-browser.json') -Raw | ConvertFrom-Json
        } catch { continue }
        if (& $Predicate $state) {
            Add-Content (Join-Path $Profile 'uzbek-browser-steps.log') "$Step $($state | ConvertTo-Json -Compress)"
            return
        }
    } while ((Get-Date) -lt $deadline)
    throw "$Step not observed. Latest state: $($state | ConvertTo-Json -Compress)"
}

$browsers = @(
    "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
    "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
    "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
)
$browser = $browsers | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $browser) { throw 'Chrome or Edge is required on this Windows runner.' }
$uri = [uri]::new((Resolve-Path "$PSScriptRoot/keyboard.html").Path).AbsoluteUri
Start-Process $browser -ArgumentList '--no-first-run', '--force-renderer-accessibility=complete', "--user-data-dir=`"$Profile/browser`"", '--new-window', $uri
Wait-BrowserState 'Browser opened the native MathML fixture' {
    param($s) $s.app -match 'chrome|msedge' -and ($s.name -match 'MathCAT NVDA keyboard check|Sinovni boshlash' -or $s.role -eq 'MATH')
}
$state = Get-Content (Join-Path $Profile 'uzbek-browser.json') -Raw | ConvertFrom-Json
if ($state.role -ne 'MATH') { Send-TestKeys @(9) }
Wait-BrowserState 'Tab reached the formula' { param($s) $s.app -match 'chrome|msedge' -and $s.role -eq 'MATH' }
Send-TestKeys @(45, 18, 77) # Insert + Alt + M
Wait-BrowserState 'NVDA entered MathCAT interaction' { param($s) $s.interaction }
Send-TestKeys @(36) # Home to the first navigable position
Wait-BrowserState 'Home reached the numerator' {
    param($s) $s.interaction -and $s.node -eq 'browser-numerator' -and $s.speech[-1] -match 'ikki'
}
Send-TestKeys @(39) # Right
Wait-BrowserState 'Right reached the denominator' {
    param($s) $s.interaction -and $s.node -eq 'browser-denominator' -and $s.speech[-1] -match 'uch'
}
Send-TestKeys @(27) # Escape
Wait-BrowserState 'Escape returned to the browser' { param($s) -not $s.interaction -and $s.app -match 'chrome|msedge' }
