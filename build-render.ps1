param(
 [Parameter(Mandatory=$true)][string]$GameDirectory,
 [Parameter(Mandatory=$true)][string]$ZombieBuddyJar,
 [Parameter(Mandatory=$true)][string]$JdkDirectory
)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=$PSScriptRoot
$mod=Join-Path $root 'bridge/Contents/mods/AcesJavaBridge'
$files=Get-ChildItem (Join-Path $mod 'common/java/vsc/render') -Filter '*.java' -File | Sort-Object Name
$out=Join-Path $root ('build/render-classes/'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $out -Force | Out-Null
$jar=Join-Path $mod '42/media/java/ProjectAcesRender.jar'
New-Item -ItemType Directory (Split-Path $jar -Parent) -Force | Out-Null
& (Join-Path $JdkDirectory 'bin/javac.exe') --release 17 -cp ((Join-Path $GameDirectory 'projectzomboid.jar')+';'+$ZombieBuddyJar) -d $out $files.FullName
if($LASTEXITCODE -ne 0){throw 'Aircraft render adapter compilation failed. B42.21+ needs a JDK capable of reading Java 25 classes.'}
& (Join-Path $JdkDirectory 'bin/jar.exe') --create --file $jar --date=2000-01-01T00:00:00Z -C $out vsc
if($LASTEXITCODE -ne 0){throw 'Aircraft render adapter packaging failed.'}
$sources=[ordered]@{}
foreach($file in $files){
 $sourceText=[IO.File]::ReadAllText($file.FullName).Replace("`r`n","`n")
 $sourceBytes=[Text.UTF8Encoding]::new($false).GetBytes($sourceText)
 $sourceHash=[Security.Cryptography.SHA256]::Create()
 try{$sources[$file.Name]=[BitConverter]::ToString($sourceHash.ComputeHash($sourceBytes)).Replace('-','').ToLowerInvariant()}finally{$sourceHash.Dispose()}
}
$manifest=[ordered]@{target='Project Zomboid 42.21-42.22; optional installed Viewpoint camera API';javaRelease=17;sourceHashNormalization='LF';sources=$sources;jarSha256=(Get-FileHash $jar -Algorithm SHA256).Hash.ToLowerInvariant()}
[IO.File]::WriteAllText((Join-Path $mod 'common/render-build.json'),($manifest | ConvertTo-Json -Depth 4)+[Environment]::NewLine,[Text.UTF8Encoding]::new($false))
Write-Host 'Built shared client/server ProjectAcesRender.jar with source/hash manifest'
