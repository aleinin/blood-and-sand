# Builds BloodAndSandLauncher.exe with the compiler that ships with Windows. Usage: launcher/build.ps1 [output exe]
param([string]$Out = "build/BloodAndSandLauncher.exe")
New-Item -ItemType Directory -Force (Split-Path $Out) | Out-Null
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /optimize /target:winexe "/out:$Out" /r:System.Windows.Forms.dll /r:System.Drawing.dll "$PSScriptRoot\Launcher.cs"
exit $LASTEXITCODE
