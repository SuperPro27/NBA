[CmdletBinding()]
param([switch]$Check)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem

$root = Split-Path -Parent $PSScriptRoot
$source = Join-Path $root 'config_tables/ui_texts.xlsx'
$output = Join-Path $root 'godot/localization/generated'
$columns = @('key', 'zh_CN', 'en', 'note')
$messages = @{}

function Read-WorkbookXml([string]$Path) {
    $entry = $archive.GetEntry($Path)
    if ($null -eq $entry) { throw "Missing workbook part $Path." }
    $stream = $entry.Open()
    try {
        $document = [System.Xml.XmlDocument]::new()
        $document.Load($stream)
        return $document
    } finally {
        $stream.Dispose()
    }
}

function Read-ExcelText($Node) {
    $runs = $Node.SelectNodes("./*[local-name()='t'] | ./*[local-name()='r']/*[local-name()='t']")
    return ($runs | ForEach-Object { $_.InnerText }) -join ''
}

$archive = [System.IO.Compression.ZipFile]::OpenRead($source)
try {
    $workbook = Read-WorkbookXml 'xl/workbook.xml'
    $sheet = $workbook.SelectSingleNode("//*[local-name()='sheet' and @name='texts']")
    if ($null -eq $sheet) { throw 'Missing texts worksheet.' }
    $relationshipId = $sheet.GetAttribute('id', 'http://schemas.openxmlformats.org/officeDocument/2006/relationships')
    $relations = Read-WorkbookXml 'xl/_rels/workbook.xml.rels'
    $target = $relations.SelectSingleNode("//*[local-name()='Relationship' and @Id='$relationshipId']").GetAttribute('Target')
    $sheetPath = if ($target.StartsWith('/')) { $target.TrimStart('/') } else { "xl/$target" }
    $data = Read-WorkbookXml $sheetPath
    $shared = @()
    if ($null -ne $archive.GetEntry('xl/sharedStrings.xml')) {
        $strings = Read-WorkbookXml 'xl/sharedStrings.xml'
        $shared = @($strings.SelectNodes("//*[local-name()='si']") | ForEach-Object { Read-ExcelText $_ })
    }

    $hasHeader = $false
    foreach ($row in $data.SelectNodes("//*[local-name()='sheetData']/*[local-name()='row']")) {
        $values = @{}
        foreach ($cell in $row.SelectNodes("./*[local-name()='c']")) {
            $address = $cell.GetAttribute('r')
            if ($null -ne $cell.SelectSingleNode("./*[local-name()='f']")) { throw "Formula in $address." }
            $raw = $cell.SelectSingleNode("./*[local-name()='v']").InnerText
            $value = switch ($cell.GetAttribute('t')) {
                'inlineStr' { Read-ExcelText ($cell.SelectSingleNode("./*[local-name()='is']")) }
                's' { $shared[[int]$raw] }
                'str' { $raw }
                default { if ($raw -ne '' -and $null -ne $raw) { throw "Expected text in $address." } }
            }
            if ([string]::IsNullOrEmpty($value)) { continue }
            $column = $address -replace '\d+$', ''
            if ($column -cnotin @('A', 'B', 'C', 'D')) { throw "Unexpected value in $address." }
            $values[$column] = $value
        }
        if ($row.GetAttribute('r') -eq '1') {
            if ((@($values.A, $values.B, $values.C, $values.D) -join ',') -cne ($columns -join ',')) {
                throw 'Invalid texts header.'
            }
            $hasHeader = $true
        } elseif ($values.Count -gt 0) {
            $key = $values.A
            if ($key -cnotmatch '^[a-z0-9_]+(\.[a-z0-9_]+)*$' -or $messages.ContainsKey($key)) {
                throw "Invalid or duplicate text key '$key'."
            }
            if ([string]::IsNullOrWhiteSpace($values.B) -or [string]::IsNullOrWhiteSpace($values.C)) {
                throw "Both translations are required for '$key'."
            }
            $messages[$key] = @{ zh_CN = $values.B; en = $values.C }
        }
    }
    if (-not $hasHeader) { throw 'Missing texts header in row 1.' }
} finally {
    $archive.Dispose()
}

foreach ($locale in @('zh_CN', 'en')) {
    $entries = foreach ($key in ($messages.Keys | Sort-Object)) {
        $text = ConvertTo-Json -InputObject $messages[$key][$locale] -Compress
        '[&"", &"{0}"]: [&{1}]' -f $key, $text
    }
    $body = $entries -join ",`n"
    $content = "[gd_resource type=`"Translation`" format=3]`n`n[resource]`nmessages = {`n$body`n}`nlocale = `"$locale`"`n"
    $path = Join-Path $output "ui_texts.$locale.tres"
    if ($Check) {
        if (-not (Test-Path -LiteralPath $path) -or [IO.File]::ReadAllText($path).Replace("`r`n", "`n") -cne $content) {
            throw "Translation is out of date: $path"
        }
    } else {
        [IO.File]::WriteAllText($path, $content, [Text.UTF8Encoding]::new($false))
    }
}

Write-Output "Verified $($messages.Count) UI text keys for zh_CN and en."
