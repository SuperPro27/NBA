param(
    [Parameter(Mandatory)] [string] $CurrentMsi,
    [Parameter(Mandatory)] [string] $PriorMsi,
    [Parameter(Mandatory)] [string] $WiX,
    [Parameter(Mandatory)] [string] $Version,
    [Parameter(Mandatory)] [string] $Stage
)

$ccgStage = (Get-Item -LiteralPath $Stage -ErrorAction Stop).FullName
$ccgCurrent = (Get-Item -LiteralPath $CurrentMsi -ErrorAction Stop).FullName
$ccgPrior = (Get-Item -LiteralPath $PriorMsi -ErrorAction Stop).FullName
$ccgAdminImage = Join-Path $ccgStage 'windows-administrative-image'
$ccgIceWork = Join-Path $ccgStage 'windows-validation'
[void][System.IO.Directory]::CreateDirectory($ccgAdminImage)
[void][System.IO.Directory]::CreateDirectory($ccgIceWork)

& $WiX msi validate $ccgCurrent -intermediateFolder $ccgIceWork *> "$ccgStage/wix-ice.log"
if ($LASTEXITCODE -ne 0) {
    Get-Content -LiteralPath "$ccgStage/wix-ice.log" -Tail 15
    throw 'Windows Installer ICE validation failed.'
}

function Get-CcgMsiProperties($Installer, [string] $Package) {
    $ccgDatabase = $Installer.OpenDatabase($Package, 0)
    $ccgQuery = 'SELECT {0}Property{0}, {0}Value{0} FROM {0}Property{0}' -f [char]96
    $ccgView = $ccgDatabase.OpenView($ccgQuery)
    $ccgView.Execute()
    $ccgValues = @{}
    while ($ccgEntry = $ccgView.Fetch()) { $ccgValues[$ccgEntry.StringData(1)] = $ccgEntry.StringData(2) }
    $ccgView.Close()
    return $ccgValues
}

$ccgInstaller = New-Object -ComObject WindowsInstaller.Installer -ErrorAction Stop
$ccgOldProperties = Get-CcgMsiProperties $ccgInstaller $ccgPrior
$ccgNewProperties = Get-CcgMsiProperties $ccgInstaller $ccgCurrent
if ($ccgNewProperties.ALLUSERS -ne '1' -or $ccgNewProperties.ProductVersion -ne $Version -or
    [version]$ccgOldProperties.ProductVersion -ge [version]$ccgNewProperties.ProductVersion -or
    -not $ccgNewProperties.UpgradeCode -or $ccgOldProperties.UpgradeCode -ne $ccgNewProperties.UpgradeCode -or
    $ccgOldProperties.ProductCode -eq $ccgNewProperties.ProductCode) {
    throw 'Windows version or upgrade identity mismatch.'
}

$ccgAdminLog = Join-Path $ccgStage 'windows-administrative-image.log'
$ccgAdminArgs = '/a "{0}" /qn TARGETDIR="{1}" /l*v "{2}"' -f $ccgCurrent,$ccgAdminImage,$ccgAdminLog
$ccgAdmin = Start-Process -FilePath 'C:\Windows\System32\msiexec.exe' -ArgumentList $ccgAdminArgs -WindowStyle Hidden -PassThru
if (-not $ccgAdmin.WaitForExit(40000)) { throw 'MSI administrative image extraction timed out.' }
if ($ccgAdmin.ExitCode -ne 0) {
    Get-Content -LiteralPath $ccgAdminLog -Tail 18 -ErrorAction SilentlyContinue
    throw "MSI administrative image extraction failed ($($ccgAdmin.ExitCode))."
}

$ccgGame = Get-ChildItem -LiteralPath $ccgAdminImage -Recurse -File -Filter 'ccg.exe' | Select-Object -First 1
if (-not $ccgGame) { throw 'MSI administrative image lacks ccg.exe.' }
foreach ($ccgFilename in @('ccg.exe','ccg.pck','THIRD_PARTY_NOTICES.txt')) {
    $ccgExtracted = Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $ccgGame.DirectoryName $ccgFilename) -ErrorAction Stop
    $ccgRaw = Get-FileHash -Algorithm SHA256 -LiteralPath "$ccgStage/windows-raw/$ccgFilename" -ErrorAction Stop
    if ($ccgExtracted.Hash -ne $ccgRaw.Hash) { throw "MSI extracted content differs: $ccgFilename." }
}

$ccgSmokeLog = Join-Path $ccgStage 'windows-extracted-startup.log'
$ccgGameProcess = Start-Process -FilePath $ccgGame.FullName -WorkingDirectory $ccgGame.DirectoryName -ArgumentList @('--headless','--quit-after','10','--log-file',$ccgSmokeLog) -WindowStyle Hidden -PassThru
if (-not $ccgGameProcess.WaitForExit(25000)) { throw 'Windows extracted-game startup timed out.' }
if ($ccgGameProcess.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $ccgSmokeLog -PathType Leaf) -or
    (Select-String -LiteralPath $ccgSmokeLog -Pattern '^(ERROR|SCRIPT ERROR):' -Quiet)) { throw 'Windows extracted-game startup failed.' }

$ccgResult = [ordered]@{
    sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $ccgCurrent).Hash.ToLowerInvariant()
    version = $ccgNewProperties.ProductVersion
    product_code = $ccgNewProperties.ProductCode
    upgrade_code = $ccgNewProperties.UpgradeCode
    prior_product_code = $ccgOldProperties.ProductCode
    signature = (Get-AuthenticodeSignature -LiteralPath $ccgCurrent).Status.ToString()
    ice_passed = $true
    administration_extract_passed = $true
    payload_hashes_passed = $true
    game_startup_passed = $true
}
$ccgResult | ConvertTo-Json | Set-Content -LiteralPath "$ccgStage/windows-verification.json" -Encoding utf8NoBOM -ErrorAction Stop
$ccgResult | ConvertTo-Json
