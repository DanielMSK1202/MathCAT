param([Parameter(Mandatory=$true)][string]$Profile)
$ErrorActionPreference = 'Stop'
Add-Type @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;

public static class TestKeyboard {
    [StructLayout(LayoutKind.Sequential)]
    private struct KeyboardInput {
        public ushort VirtualKey, Scan;
        public uint Flags, Time;
        public UIntPtr ExtraInfo;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct MouseInput {
        public int X, Y;
        public uint Data, Flags, Time;
        public UIntPtr ExtraInfo;
    }

    [StructLayout(LayoutKind.Explicit)]
    private struct InputData {
        [FieldOffset(0)] public KeyboardInput Keyboard;
        [FieldOffset(0)] public MouseInput Mouse;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct Input {
        public uint Type;
        public InputData Data;
    }

    [DllImport("user32.dll", SetLastError = true)]
    private static extern uint SendInput(uint count, Input[] inputs, int inputSize);

    public static void Send(ushort scan, bool keyUp) {
        const uint ScanCode = 8, Extended = 1, KeyUp = 2;
        var input = new Input {
            Type = 1,
            Data = new InputData { Keyboard = new KeyboardInput {
                Scan = (ushort)(scan & 0xff),
                Flags = ScanCode | (scan > 0xff ? Extended : 0) | (keyUp ? KeyUp : 0)
            }}
        };
        if (SendInput(1, new[] {input}, Marshal.SizeOf<Input>()) != 1)
            throw new Win32Exception(Marshal.GetLastWin32Error());
    }
}
'@
function Send-TestKeys([uint16[]]$Scans) {
    foreach ($scan in $Scans) {
        [TestKeyboard]::Send($scan, $false)
        Start-Sleep -Milliseconds 70
    }
    for ($i = $Scans.Length - 1; $i -ge 0; $i--) {
        [TestKeyboard]::Send($Scans[$i], $true)
        Start-Sleep -Milliseconds 70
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
if ($state.role -ne 'MATH') { Send-TestKeys @(0x0F) }
Wait-BrowserState 'Tab reached the formula' { param($s) $s.app -match 'chrome|msedge' -and $s.role -eq 'MATH' }
Send-TestKeys @(0xE052, 0x38, 0x32) # Extended Insert + left Alt + M
Wait-BrowserState 'NVDA entered MathCAT interaction at the numerator' {
    param($s) $s.interaction -and $s.node -eq 'browser-numerator' -and $s.speech[-1] -match 'ikki'
}
Send-TestKeys @(0xE04D) # Extended Right Arrow
Wait-BrowserState 'Right reached the denominator' {
    param($s) $s.interaction -and $s.node -eq 'browser-denominator' -and $s.speech[-1] -match 'uch'
}
Send-TestKeys @(0xE047) # Extended Home
Wait-BrowserState 'Home returned to the numerator' {
    param($s) $s.interaction -and $s.node -eq 'browser-numerator' -and $s.speech[-1] -match 'ikki'
}
Send-TestKeys @(0x01) # Escape
Wait-BrowserState 'Escape returned to the browser' { param($s) -not $s.interaction -and $s.app -match 'chrome|msedge' }
