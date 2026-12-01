param(
    [string]$Path = (Join-Path $PSScriptRoot '..\dist\Offiz.msix'),
    [switch]$RequireTrustedSignature
)

$ErrorActionPreference = 'Stop'
$package = (Resolve-Path -LiteralPath $Path).Path
if ([IO.Path]::GetExtension($package) -ine '.msix') { throw 'O arquivo precisa ter extensão .msix.' }

Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead($package)
try {
    $entries = $zip.Entries | ForEach-Object { $_.FullName.Replace('\', '/') }
    foreach ($required in @(
        '[Content_Types].xml', 'AppxManifest.xml', 'AppxBlockMap.xml', 'app/Offiz.exe',
        'app/resources/app.asar', 'assets/StoreLogo.png', 'assets/Square44x44Logo.png', 'assets/Square150x150Logo.png'
    )) {
        if ($required -cnotin $entries) { throw "Arquivo obrigatório ausente do MSIX: $required" }
    }
    $reader = [IO.StreamReader]::new($zip.GetEntry('AppxManifest.xml').Open())
    try { [xml]$manifest = $reader.ReadToEnd() } finally { $reader.Dispose() }
    $identity = $manifest.Package.Identity
    $application = $manifest.Package.Applications.Application
    $version = [version]$identity.Version
    if ($identity.ProcessorArchitecture -cne 'x64' -or $version.Major -lt 1 -or $version.Revision -ne 0) {
        throw 'A arquitetura ou a versão do MSIX está incorreta.'
    }
    if ($application.Id -cne 'Offiz' -or $application.Executable -cne 'app\Offiz.exe' -or
        $application.EntryPoint -cne 'Windows.FullTrustApplication' -or
        !$manifest.SelectSingleNode('//*[local-name()="Capability" and @Name="runFullTrust"]')) {
        throw 'O ponto de entrada ou a capacidade do motor local está incorreto.'
    }
    if ($RequireTrustedSignature -and 'AppxSignature.p7x' -cnotin $entries) {
        throw 'A publicação exige um MSIX assinado.'
    }
} finally {
    $zip.Dispose()
}

if ($RequireTrustedSignature) {
    $signature = Get-AuthenticodeSignature -LiteralPath $package
    if ($signature.Status -ne 'Valid') { throw "Assinatura do MSIX inválida: $($signature.Status)." }
    if ($identity.Name -cne $env:OFFIZ_MSIX_IDENTITY_NAME -or $identity.Publisher -cne $env:OFFIZ_MSIX_PUBLISHER) {
        throw 'A identidade do MSIX difere da identidade configurada para publicação.'
    }
}

Get-FileHash -LiteralPath $package -Algorithm SHA256
