param(
    [Parameter(Mandatory=$true)][string]$GameDirectory,
    [Parameter(Mandatory=$true)][string]$ZombieBuddyJar,
    [Parameter(Mandatory=$true)][string]$JdkDirectory,
    [string[]]$OptionalJars = @(),
    [string[]]$RequiredPrefixes = @(),
    [string]$OutputDirectory = (Join-Path $PSScriptRoot '../build/patch-signature-tests')
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$bridge = (Resolve-Path (Join-Path $root 'bridge/Contents/mods/AcesJavaBridge/42/media/java/ProjectAcesRender.jar')).Path
$game = (Resolve-Path (Join-Path $GameDirectory 'projectzomboid.jar')).Path
$dependencies = @($bridge, $game, (Resolve-Path $ZombieBuddyJar).Path)
foreach ($jar in $OptionalJars) { $dependencies += (Resolve-Path -LiteralPath $jar).Path }
$out = (New-Item -ItemType Directory -Path $OutputDirectory -Force).FullName
$classpath = ($dependencies + $out) -join [IO.Path]::PathSeparator

& (Join-Path $JdkDirectory 'bin/javac.exe') -cp $classpath -d $out (Join-Path $PSScriptRoot 'NativePatchSignatureCheck.java')
if ($LASTEXITCODE -ne 0) { throw 'Patch signature check compilation failed' }
$manifest = Join-Path $out 'agent-manifest.txt'
[IO.File]::WriteAllText($manifest, "Premain-Class: NativePatchSignatureCheck`nCan-Redefine-Classes: true`nCan-Retransform-Classes: true`n")
$agent = Join-Path $out 'patch-signature-agent.jar'
& (Join-Path $JdkDirectory 'bin/jar.exe') cfm $agent $manifest -C $out NativePatchSignatureCheck.class
if ($LASTEXITCODE -ne 0) { throw 'Patch signature check agent packaging failed' }
& (Join-Path $JdkDirectory 'bin/java.exe') "-javaagent:$agent" -cp $classpath NativePatchSignatureCheck $bridge @RequiredPrefixes
if ($LASTEXITCODE -ne 0) { throw 'Installed patch signature mismatch' }
