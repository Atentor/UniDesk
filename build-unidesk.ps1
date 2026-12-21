[CmdletBinding()]
param([switch]$Clean, [switch]$Icons, [switch]$Portable, [switch]$Check)

$ErrorActionPreference = 'Stop'
$rootDir = $PSScriptRoot
$missing = [Collections.Generic.List[string]]::new()
$savedEnvironment = @{}
foreach ($key in 'PATH','UNIDESK_PYTHON','VCPKG_ROOT','VCPKG_INSTALLED_ROOT','LIBCLANG_PATH','CARGO_TARGET_DIR','RUSTUP_TOOLCHAIN') {
    $savedEnvironment[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
}

function Invoke-Checked($Program, [string[]]$Arguments) {
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Program falhou (código $LASTEXITCODE)." }
}

function Test-Requirement($Label, $Value) {
    if ($Value) { Write-Host "[OK] $Label" }
    else { $missing.Add($Label); Write-Host "[FALTA] $Label" }
}

function Find-CommandPath($Name) {
    $item = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($item) { $item.Source }
}

function Test-PythonModule($Module) {
    & $python -c "import importlib.util,sys; sys.exit(importlib.util.find_spec('$Module') is None)"
    Test-Requirement "Python com o módulo $Module" ($LASTEXITCODE -eq 0)
}

function Confirm-Requirements {
    if ($missing.Count) { throw ("Requisitos ausentes ou incompatíveis: " + ($missing -join ', ')) }
}

function Add-BinDirectory($Directory) {
    if ($Directory -and (Test-Path -LiteralPath $Directory -PathType Container)) {
        $env:PATH = "$Directory;$env:PATH"
    }
}

function Remove-DistributionDirectory($Directory) {
    if (!(Test-Path -LiteralPath $Directory)) { return }
    $parent = (Resolve-Path -LiteralPath (Join-Path $rootDir 'dist/windows')).Path
    $actual = (Resolve-Path -LiteralPath $Directory).Path
    if ([IO.Path]::GetDirectoryName($actual) -ne $parent -or
        [IO.Path]::GetFileName($actual) -notmatch '^x64\.(pending|previous)-[a-f0-9]{32}$' -or
        (Get-Item -LiteralPath $actual).Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "Diretório de saída inesperado: $actual"
    }
    Remove-Item -LiteralPath $actual -Recurse -Force
}

function Confirm-Executable($Path, $ExpectedName, $Icon) {
    $version = [Diagnostics.FileVersionInfo]::GetVersionInfo($Path)
    if ($version.OriginalFilename -cne $ExpectedName -or $version.ProductName -cne $app.name -or
        $version.CompanyName -cne $app.company -or $version.FileDescription -cne $app.description -or
        $version.InternalName -cne [IO.Path]::GetFileNameWithoutExtension($ExpectedName) -or
        $version.FileMajorPart -ne $projectVersion.Major -or $version.FileMinorPart -ne $projectVersion.Minor -or
        $version.FileBuildPart -ne $projectVersion.Build) { throw "Metadados incorretos: $Path" }
    Invoke-Checked $python @('scripts/verify_windows_icon.py', $Path, $Icon)
}

Push-Location -LiteralPath $rootDir
$logDirectory = Join-Path $rootDir 'logs'
$null = New-Item $logDirectory -ItemType Directory -Force
$log = Join-Path $logDirectory ("build-{0:yyyyMMdd-HHmmss}-{1}.log" -f (Get-Date), $PID)
Start-Transcript -Path $log | Out-Null
try {
    if (($Icons -and ($Clean -or $Portable -or $Check)) -or ($Check -and ($Clean -or $Portable))) {
        throw 'Use -Icons ou -Check isoladamente.'
    }
    $python = $env:UNIDESK_PYTHON
    if (!$python) { $python = Find-CommandPath python.exe }
    $pythonOK = $python -and (Test-Path -LiteralPath $python -PathType Leaf)
    if ($pythonOK) {
        & $python -c 'import sys,tomllib; print(sys.version.split()[0]); sys.exit(sys.version_info < (3,11))'
        $pythonOK = $LASTEXITCODE -eq 0
    }
    Test-Requirement 'Python 3.11 ou superior (PATH ou UNIDESK_PYTHON)' $pythonOK
    if ($pythonOK) {
        $env:UNIDESK_PYTHON = (Resolve-Path -LiteralPath $python).Path
        if ($Icons -or $Clean -or $Check) { Test-PythonModule PIL }
        if ($Portable -or $Check) { Test-PythonModule brotli }
        if (!$Icons) {
            $profileJson = & $python -c "import json,tomllib; print(json.dumps(tomllib.load(open('branding/config.toml','rb'))))"
            if ($LASTEXITCODE -ne 0) { throw 'Falha ao ler branding/config.toml.' }
            $distributionProfile = $profileJson | ConvertFrom-Json
            $app = $distributionProfile.application
            $publicKey = $distributionProfile.server.public_key
            try {
                $rawKey = [Convert]::FromBase64String($publicKey)
                $validKey = $rawKey.Length -eq 32 -and [Convert]::ToBase64String($rawKey) -ceq $publicKey
            } catch [FormatException] { $validKey = $false }
            if (!$validKey) { Write-Warning 'Chave pública incompatível. Confira o id_ed25519.pub original do hbbs antes de usar o serviço por ID.' }
        }
    }
    if ($Icons) {
        Confirm-Requirements
        Invoke-Checked $python @('scripts/generate_icons.py')
        return
    }
    Test-Requirement 'Windows x64 (processo de compilação x64)' ($env:PROCESSOR_ARCHITECTURE -eq 'AMD64')
    foreach ($tool in 'git','rustup','cargo','rustc','flutter','dart') {
        Test-Requirement "$tool no PATH" (Find-CommandPath $tool)
    }
    if (Find-CommandPath git) {
        $modules = @(git submodule status --recursive)
        Test-Requirement 'Submódulos nos commits do checkout' ($LASTEXITCODE -eq 0 -and $modules -and !($modules -match '^[-+U]'))
    }
    if (Find-CommandPath rustup) {
        $versions = @(rustup toolchain list)
        $pinned = $versions | Where-Object { $_ -match '^1\.75(\.0)?-x86_64-pc-windows-msvc\b' } | Select-Object -First 1
        if ($pinned) { $env:RUSTUP_TOOLCHAIN = ($pinned -split ' ')[0] }
        Test-Requirement 'Toolchain Rust 1.75 MSVC x64 do projeto' $pinned
    }
    if (Find-CommandPath flutter) {
        $flutterVersion = (flutter --version --machine | Out-String | ConvertFrom-Json).frameworkVersion
        Test-Requirement "Flutter 3.24.5 (detectado $flutterVersion)" ($flutterVersion -eq '3.24.5')
        $flutterDir = $env:FLUTTER_ROOT
        if (!$flutterDir) { $flutterDir = Split-Path (Split-Path (Find-CommandPath flutter)) }
        $engine = Join-Path $flutterDir 'bin/cache/artifacts/engine/windows-x64-release/flutter_windows.dll'
        $custom = (Test-Path -LiteralPath $engine) -and
            (Get-FileHash -LiteralPath $engine -Algorithm SHA256).Hash -eq '295d3767a5e5c4017f4877e67a4a8926178ecdfbb1196c3bd21ec5f5097f5ed3'
        Test-Requirement 'Engine Windows x64 do workflow (SHA-256 da DLL)' $custom
        if (Find-CommandPath git) {
            $patch = Join-Path $rootDir '.github/patches/flutter_3.24.4_dropdown_menu_enableFilter.diff'
            git -C $flutterDir apply --reverse --check --quiet $patch
            Test-Requirement 'Patch dropdown do SDK Flutter aplicado' ($LASTEXITCODE -eq 0)
        }
    }
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
    $vsRoot = if (Test-Path -LiteralPath $vswhere) {
        & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    }
    Test-Requirement 'Visual Studio com MSVC x64' $vsRoot
    if ($vsRoot) {
        $msvc = Get-ChildItem -Path "$vsRoot/VC/Tools/MSVC/*/bin/Hostx64/x64/cl.exe" -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
        Test-Requirement 'Compilador cl.exe x64' $msvc
        Add-BinDirectory "$vsRoot/Common7/IDE/CommonExtensions/Microsoft/CMake/CMake/bin"
        $crt = Get-ChildItem -Path "$vsRoot/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT/msvcp140.dll" -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
        Test-Requirement 'Runtime redistribuível do MSVC x64' $crt
    }
    Test-Requirement 'CMake' (Find-CommandPath cmake)
    $sdkRoot = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows Kits\Installed Roots' -ErrorAction SilentlyContinue).KitsRoot10
    $sdkRC = if ($sdkRoot) { Get-ChildItem -Path "$sdkRoot/bin/10.*/x64/rc.exe" | Select-Object -First 1 }
    Test-Requirement 'Windows SDK com compilador de recursos x64' $sdkRC
    if (!$env:LIBCLANG_PATH) {
        $clang = Find-CommandPath clang
        $dirs = @("$env:ProgramFiles/LLVM/bin")
        if ($clang) { $dirs = @([IO.Path]::GetDirectoryName($clang)) + $dirs }
        if ($vsRoot) { $dirs += "$vsRoot/VC/Tools/Llvm/x64/bin" }
        $env:LIBCLANG_PATH = $dirs | Where-Object { Test-Path -LiteralPath (Join-Path $_ 'libclang.dll') } | Select-Object -First 1
    }
    Add-BinDirectory $env:LIBCLANG_PATH
    Test-Requirement 'LLVM/Clang e libclang.dll (CI usa 15.0.6)' ($env:LIBCLANG_PATH -and (Test-Path -LiteralPath "$env:LIBCLANG_PATH/libclang.dll") -and (Find-CommandPath clang))
    if (!$env:VCPKG_ROOT) {
        $vcpkg = Find-CommandPath vcpkg
        if ($vcpkg) { $env:VCPKG_ROOT = [IO.Path]::GetDirectoryName($vcpkg) }
        elseif (Test-Path -LiteralPath 'vcpkg/vcpkg.exe') { $env:VCPKG_ROOT = (Resolve-Path 'vcpkg').Path }
    }
    Test-Requirement 'vcpkg.exe em VCPKG_ROOT' ($env:VCPKG_ROOT -and (Test-Path -LiteralPath "$env:VCPKG_ROOT/vcpkg.exe"))
    if ($env:VCPKG_ROOT) {
        # hwcodec usa este caminho diretamente, inclusive quando outros crates aceitam um override.
        $env:VCPKG_INSTALLED_ROOT = Join-Path $env:VCPKG_ROOT 'installed'
        $list = Join-Path $env:VCPKG_INSTALLED_ROOT 'vcpkg/info'
        foreach ($port in 'aom','libjpeg-turbo','opus','libvpx','libyuv','mfx-dispatch','ffmpeg') {
            Test-Requirement "vcpkg $port x64-windows-static" (Get-ChildItem -Path "$list/${port}_*_x64-windows-static.list" -ErrorAction SilentlyContinue)
        }
    }
    foreach ($file in 'src/bridge_generated.rs','src/bridge_generated.io.rs','flutter/lib/generated_bridge.dart','flutter/lib/generated_bridge.freezed.dart') {
        Test-Requirement "Bridge x64 do mesmo código: $file" (Test-Path -LiteralPath $file -PathType Leaf)
    }
    Confirm-Requirements
    if ($Check) { Write-Host 'Ambiente de compilação disponível.'; return }
    $env:CARGO_TARGET_DIR = Join-Path $rootDir 'target'
    if ($Clean) {
        Invoke-Checked cargo @('clean','--release')
        Push-Location 'flutter'
        try { Invoke-Checked flutter @('clean') } finally { Pop-Location }
        Invoke-Checked $python @('scripts/generate_icons.py')
    }
    $projectVersion = [version](& $python -c "import tomllib; print(tomllib.load(open('Cargo.toml','rb'))['package']['version'])")
    Push-Location 'flutter'
    try { Invoke-Checked flutter @('pub','get','--enforce-lockfile') } finally { Pop-Location }
    Invoke-Checked $python @('build.py','--flutter','--portable','--skip-portable-pack','--hwcodec','--vram')
    $bundle = Join-Path $rootDir 'flutter/build/windows/x64/runner/Release'
    foreach ($file in $app.executable,'librustdesk.dll','dylib_virtual_display.dll','flutter_windows.dll','data/icudtl.dat','data/app.so','data/flutter_assets','LICENCE') {
        if (!(Test-Path -LiteralPath (Join-Path $bundle $file))) { throw "Item ausente no Release: $file" }
    }
    $dist = Join-Path $rootDir 'dist/windows'
    foreach ($directory in (Join-Path $rootDir 'dist'), $dist) {
        if ((Test-Path -LiteralPath $directory) -and
            ((Get-Item -LiteralPath $directory).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "A pasta de distribuição aponta para outro local: $directory"
        }
    }
    $id = [Guid]::NewGuid().ToString('N')
    $stage = Join-Path $dist "x64.pending-$id"
    $release = Join-Path $stage 'Release'
    $null = New-Item $release -ItemType Directory -Force
    try {
        Get-ChildItem -LiteralPath $bundle | Where-Object { $_.Name -ne 'rustdesk.exe' -and $_.Extension -notin '.pdb','.lib','.exp' } | Copy-Item -Destination $release -Recurse
        Get-ChildItem -LiteralPath $crt.DirectoryName -Filter '*.dll' | Copy-Item -Destination $release -Force
        if ($env:UNIDESK_WINDOWS_EXTRAS) {
            foreach ($file in 'usbmmidd_v2','drivers','printer_driver_adapter.dll','WindowInjection.dll') {
                $extra = Join-Path $env:UNIDESK_WINDOWS_EXTRAS $file
                if (!(Test-Path -LiteralPath $extra)) { throw "Complemento upstream ausente: $extra" }
                Copy-Item -LiteralPath $extra -Destination $release -Recurse -Force
            }
        }
        $relative = @("Release/$($app.executable)")
        Confirm-Executable (Join-Path $release $app.executable) $app.executable 'flutter/windows/runner/resources/app_icon.ico'
        if ($Portable) {
            Push-Location 'libs/portable'
            try {
                Invoke-Checked $python @('generate.py','-f',$release,'-e',(Join-Path $release $app.executable))
            } finally { Pop-Location }
            $packed = Join-Path $stage $app.portable
            Copy-Item -LiteralPath (Join-Path "$env:CARGO_TARGET_DIR/release" $app.portable) -Destination $packed
            Confirm-Executable $packed $app.portable 'res/icon.ico'
            $relative += $app.portable
        }
        $sums = foreach ($file in $relative) {
            $hash = (Get-FileHash -LiteralPath (Join-Path $stage $file) -Algorithm SHA256).Hash.ToLowerInvariant()
            "$hash  $file"
        }
        $sums | Set-Content -LiteralPath (Join-Path $stage 'SHA256SUMS.txt') -Encoding Ascii
        $destination = Join-Path $dist 'x64'
        $old = Join-Path $dist "x64.previous-$id"
        if (Test-Path -LiteralPath $destination) {
            $actual = (Resolve-Path -LiteralPath $destination).Path
            if ($actual -ne [IO.Path]::GetFullPath($destination) -or (Get-Item -LiteralPath $destination).Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Destino de distribuição inesperado: $destination"
            }
            [IO.Directory]::Move($actual, $old)
        }
        try { [IO.Directory]::Move($stage, $destination) }
        catch {
            if (Test-Path -LiteralPath $old) { [IO.Directory]::Move($old, $destination) }
            throw
        }
        Remove-DistributionDirectory $old
        Write-Host "Distribuição validada em $destination"
    } finally { Remove-DistributionDirectory $stage }
} finally {
    foreach ($key in $savedEnvironment.Keys) {
        [Environment]::SetEnvironmentVariable($key, $savedEnvironment[$key], 'Process')
    }
    Write-Host "Log: $log"
    Stop-Transcript | Out-Null
    Pop-Location
}
