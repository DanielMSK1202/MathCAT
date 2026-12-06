param(
    [Parameter(Mandatory=$true)][string]$CoreCheckout,
    [Parameter(Mandatory=$true)][string]$BuildDir
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
if ((python -c 'import platform, sys; print(platform.machine(), sys.version_info.major, sys.version_info.minor)') -ne 'AMD64 3 13') {
    throw 'Use CPython 3.13 x64 for this NVDA test add-on.'
}
$CoreCheckout = (Resolve-Path $CoreCheckout).Path
$BuildDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($BuildDir)
if (Test-Path $BuildDir) { throw 'Use a new build directory.' }
New-Item -ItemType Directory $BuildDir | Out-Null
$engine = (git -C $CoreCheckout rev-parse HEAD).Trim()
$wrapper = '7d58da0c5f2f166e9f3058f108247e9e91b4deaa'
git clone --no-local $CoreCheckout "$BuildDir/MathCAT"
git -C "$BuildDir/MathCAT" checkout --detach $engine
git clone https://github.com/daisy/MathCATForPython.git "$BuildDir/MathCATForPython"
git -C "$BuildDir/MathCATForPython" checkout --detach $wrapper
python "$PSScriptRoot/prepare_binding.py" "$BuildDir/MathCAT" "$BuildDir/MathCATForPython"
Copy-Item "$PSScriptRoot/binding-Cargo.lock" "$BuildDir/MathCATForPython/Cargo.lock"
Push-Location "$BuildDir/MathCATForPython"
try {
    rustup target add x86_64-pc-windows-msvc
    cargo build --locked --target x86_64-pc-windows-msvc --release
    $plugin = 'addon/globalPlugins/MathCAT'
    Copy-Item 'target/x86_64-pc-windows-msvc/release/libmathcat_py.dll' "$plugin/libmathcat_py_x64.pyd"
    python "$PSScriptRoot/smoke.py" "$plugin/libmathcat_py_x64.pyd" "$plugin/Rules"
    $addonVersion = "0.7.15-uz.$($engine.Substring(0, 8))"
    python -m SCons "version=$addonVersion" 'versionNumber=0.7.15'
    $addon = Get-Item "MathCAT-$addonVersion.nvda-addon"
    python "$PSScriptRoot/check_addon.py" $addon.FullName "$plugin/libmathcat_py_x64.pyd" "$plugin/Rules"
    Copy-Item $addon "$BuildDir/$($addon.Name)"
    $hash = (Get-FileHash $addon -Algorithm SHA256).Hash
    @("MathCAT $engine", "MathCATForPython $wrapper", "SHA256 $hash", (rustc -V), (python -V)) |
        Set-Content "$BuildDir/build-record.txt"
    Copy-Item Cargo.lock "$BuildDir/binding-Cargo.lock"
} finally {
    Pop-Location
}
