param(
    [string]$SdkRoot = $(if ($env:QNX660_SDK) { $env:QNX660_SDK } else { 'C:\qnx660' })
)

$ErrorActionPreference = 'Stop'

$repo = $PSScriptRoot
$src  = Join-Path $repo 'src'
$out  = Join-Path $repo 'out'
$objDir = Join-Path $out 'obj'
$logDir = Join-Path $out 'logs'

$qnxHost   = Join-Path $SdkRoot 'host\win32\x86'
$qnxTarget = Join-Path $SdkRoot 'target\qnx6'
$targetArm = Join-Path $qnxTarget 'armle-v7'
$inc       = Join-Path $qnxTarget 'usr\include'

$gcc = Join-Path $qnxHost 'usr\bin\arm-unknown-nto-qnx6.6.0eabi-gcc.exe'
if (-not (Test-Path -LiteralPath $gcc)) { throw "QNX 6.6 gcc not found: $gcc" }
foreach ($p in $inc, $targetArm) {
    if (-not (Test-Path -LiteralPath $p)) { throw "QNX 6.6 SDK path not found: $p" }
}
if (-not (Test-Path -LiteralPath (Join-Path $targetArm 'lib\libnetdrvrS.a')) -and
    -not (Test-Path -LiteralPath (Join-Path $targetArm 'usr\lib\libnetdrvrS.a'))) {
    throw "QNX 6.6 io-pkt libraries not found under $targetArm"
}

$env:QNX_HOST   = ($qnxHost -replace '\\', '/')
$env:QNX_TARGET = ($qnxTarget -replace '\\', '/')
$env:PATH       = "$qnxHost\usr\bin;$env:PATH"
New-Item -ItemType Directory -Force -Path $out, $objDir, $logDir | Out-Null

function Run-Gcc {
    param([string[]]$Arguments, [string]$Label)
    $outLog = Join-Path $logDir ($Label + '.out.txt')
    $errLog = Join-Path $logDir ($Label + '.err.txt')
    $p = Start-Process -FilePath $gcc -ArgumentList $Arguments -NoNewWindow -Wait -PassThru `
        -RedirectStandardOutput $outLog -RedirectStandardError $errLog
    if ($p.ExitCode -ne 0) {
        if (Test-Path -LiteralPath $outLog) { Get-Content -LiteralPath $outLog -Tail 30 | Write-Host }
        if (Test-Path -LiteralPath $errLog) { Get-Content -LiteralPath $errLog -Tail 40 | Write-Host }
        throw "$Label failed (rc=$($p.ExitCode))"
    }
}

$common = @('-std=gnu99', '-O2', '-D_QNX_SOURCE', '-static', '-march=armv7-a', '-marm',
    '-isystem', $inc, '-I', $src)
Run-Gcc ($common + @((Join-Path $src 'sdhc.c'), (Join-Path $src 'wifi-probe.c'),
    '-o', (Join-Path $out 'wifi-probe'))) 'wifi-probe'
Run-Gcc ($common + @((Join-Path $src 'sdhc.c'), (Join-Path $src 'bwfm_chip.c'),
    (Join-Path $src 'wifi-fwload.c'), '-o', (Join-Path $out 'wifi-fwload'))) 'wifi-fwload'

$cflags = @('-c', '-fPIC', '-O2', '-std=gnu99', '-D_QNX_SOURCE', '-D_KERNEL', '-DALTQ',
    '-fno-builtin-log', '-march=armv7-a', '-marm',
    '-I', $src, '-I', (Join-Path $src 'bwfm'),
    '-I', (Join-Path $inc 'io-pkt'), '-I', (Join-Path $inc 'io-pkt\sys-nto'),
    '-isystem', $inc)
$objs = @()
foreach ($pair in @(
    @('sdhc.c', 'sdhc.o'),
    @('bwfm\if_bwfm_qnx.c', 'if_bwfm_qnx.o'),
    @('bwfm\bwfm.c', 'bwfm.o'),
    @('bwfm\bwfm_qnx.c', 'bwfm_qnx.o'))) {
    $of = Join-Path $objDir $pair[1]
    Run-Gcc ($cflags + @((Join-Path $src $pair[0]), '-o', $of)) $pair[1]
    $objs += $of
}

$soOut = Join-Path $out 'devnp-bwfm.so'
Run-Gcc (@('-shared', '-Wl,-soname,devnp-bwfm.so', '-Wl,--allow-shlib-undefined', '-static-libgcc',
    '-L', (Join-Path $targetArm 'usr\lib'), '-L', (Join-Path $targetArm 'lib')) + $objs +
    @('-lnetdrvrS', '-ldrvrS', '-lcacheS', '-lm', '-o', $soOut)) 'devnp-bwfm-link'

foreach ($leaf in 'devnp-bwfm.so', 'wifi-probe', 'wifi-fwload') {
    $f = Join-Path $out $leaf
    $info = Get-Item -LiteralPath $f
    $hash = (Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash
    Write-Host ("{0}: {1:N0} bytes  SHA256 {2}" -f $leaf, $info.Length, $hash)
}
Write-Host 'BUILD OK'
