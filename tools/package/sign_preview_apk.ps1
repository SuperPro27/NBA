param(
    [Parameter(Mandatory)] [string] $BuildTools,
    [Parameter(Mandatory)] [string] $KeyStore,
    [Parameter(Mandatory)] [string] $ProtectedPassword,
    [Parameter(Mandatory)] [string] $Unsigned,
    [Parameter(Mandatory)] [string] $Aligned,
    [Parameter(Mandatory)] [string] $Signed,
    [string] $RequiredAsset = 'assets/assets/ui/fonts/noto_sans_sc_variable.ttf.import'
)

$logDirectory = Split-Path -Parent ([IO.Path]::GetFullPath($Signed))
$ccgSigningCredential = Get-Content -Raw -LiteralPath $ProtectedPassword -ErrorAction Stop | ConvertTo-SecureString -ErrorAction Stop
$env:CCG_LOCAL_PREVIEW_KEY_PASSWORD = [System.Net.NetworkCredential]::new('', $ccgSigningCredential).Password
try {
    & "$BuildTools/zipalign.exe" -f -P 16 4 $Unsigned $Aligned
    if ($LASTEXITCODE -ne 0) { throw "APK alignment failed ($LASTEXITCODE)." }

    & "$BuildTools/apksigner.bat" sign --ks $KeyStore --ks-key-alias ccg-local-preview --ks-pass env:CCG_LOCAL_PREVIEW_KEY_PASSWORD --out $Signed $Aligned
    if ($LASTEXITCODE -ne 0) { throw "APK signing failed ($LASTEXITCODE)." }
} finally {
    Remove-Item Env:CCG_LOCAL_PREVIEW_KEY_PASSWORD -ErrorAction SilentlyContinue
}

& "$BuildTools/zipalign.exe" -c -P 16 4 $Signed
if ($LASTEXITCODE -ne 0) { throw "Signed APK alignment check failed ($LASTEXITCODE)." }

& "$BuildTools/apksigner.bat" verify --verbose --print-certs $Signed | Tee-Object -FilePath "$logDirectory/android-verify.log"
if ($LASTEXITCODE -ne 0) { throw "APK signature verification failed ($LASTEXITCODE)." }

$ccgAndroidMetadata = & "$BuildTools/aapt2.exe" dump badging $Signed 2> "$logDirectory/android-aapt2-stderr.log"
if ($LASTEXITCODE -ne 0) { throw "APK manifest inspection failed ($LASTEXITCODE)." }
$ccgAndroidMetadata | Set-Content -Encoding utf8 -LiteralPath "$logDirectory/android-aapt2-badging.log"
$ccgAndroidMetadata | Select-String -Pattern '^package:|^minSdkVersion:|^targetSdkVersion:|^native-code:|^launchable-activity:'

$ccgApkZip = [System.IO.Compression.ZipFile]::OpenRead($Signed)
try {
    $ccgNativeLibraries = @($ccgApkZip.Entries | Where-Object { $_.FullName -match '^lib/[^/]+/.+\.so$' })
    if (-not $ccgNativeLibraries -or ($ccgNativeLibraries | Where-Object { $_.FullName -notlike 'lib/arm64-v8a/*' })) {
        throw 'Unexpected native architecture in the APK.'
    }
    foreach ($ccgResourcePath in @('assets/project.binary', 'assets/THIRD_PARTY_NOTICES.txt', $RequiredAsset)) {
        if (-not $ccgApkZip.GetEntry($ccgResourcePath)) { throw "APK is missing $ccgResourcePath." }
    }
} finally {
    $ccgApkZip.Dispose()
}
