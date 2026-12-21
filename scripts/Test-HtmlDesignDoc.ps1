[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$HtmlPath,

    [string]$OutputDirectory,

    [switch]$SkipRender,

    [switch]$AllowTemplatePlaceholders,

    [switch]$Json
)

$ErrorActionPreference = 'Stop'

function Add-CheckResult {
    param(
        [System.Collections.Generic.List[object]]$Results,
        [string]$Name,
        [bool]$Passed,
        [string]$Evidence
    )
    $Results.Add([pscustomobject]@{
        name = $Name
        passed = $Passed
        evidence = $Evidence
    })
}

function Find-Edge {
    $candidates = @(
        'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe',
        'C:\Program Files\Microsoft\Edge\Application\msedge.exe'
    )
    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate) {
            return $candidate
        }
    }
    $edgeCommand = Get-Command 'msedge.exe' -ErrorAction SilentlyContinue
    if ($edgeCommand) {
        return $edgeCommand.Source
    }
    return $null
}

function Find-PlaywrightRuntime {
    $runtimeRoot = Join-Path $env:USERPROFILE '.cache\codex-runtimes\codex-primary-runtime\dependencies\node'
    $bundledNode = Join-Path $runtimeRoot 'bin\node.exe'
    $bundledModules = Join-Path $runtimeRoot 'node_modules'
    if ((Test-Path -LiteralPath $bundledNode) -and (Test-Path -LiteralPath (Join-Path $bundledModules 'playwright'))) {
        return [pscustomobject]@{ nodePath = $bundledNode; nodeModules = $bundledModules }
    }
    $nodeCommand = Get-Command 'node.exe' -ErrorAction SilentlyContinue
    if ($nodeCommand -and $env:NODE_PATH -and (Test-Path -LiteralPath (Join-Path $env:NODE_PATH 'playwright'))) {
        return [pscustomobject]@{ nodePath = $nodeCommand.Source; nodeModules = $env:NODE_PATH }
    }
    return $null
}

function Invoke-PlaywrightRender {
    param(
        [object]$Runtime,
        [string]$HtmlFile,
        [string]$OutputPath,
        [string]$EdgePath
    )
    $renderScript = Join-Path $PSScriptRoot 'render-html.cjs'
    $previousNodePath = $env:NODE_PATH
    try {
        $env:NODE_PATH = $Runtime.nodeModules
        $renderOutput = & $Runtime.nodePath $renderScript $HtmlFile $OutputPath $EdgePath 2>&1
        if ($LASTEXITCODE -ne 0) {
            throw "Playwright render failed: $($renderOutput -join [Environment]::NewLine)"
        }
        return ($renderOutput -join '') | ConvertFrom-Json
    } finally {
        $env:NODE_PATH = $previousNodePath
    }
}

function Invoke-EdgeScreenshot {
    param(
        [string]$EdgePath,
        [string]$Uri,
        [string]$ScreenshotPath,
        [int]$Width,
        [int]$Height,
        [string]$ProfileDirectory
    )

    $arguments = @(
        '--headless=new',
        '--disable-gpu',
        '--disable-extensions',
        '--disable-background-networking',
        '--no-first-run',
        '--no-default-browser-check',
        "--user-data-dir=$ProfileDirectory",
        "--window-size=$Width,$Height",
        "--screenshot=$ScreenshotPath",
        $Uri
    )

    $process = Start-Process -FilePath $EdgePath -ArgumentList $arguments -PassThru -WindowStyle Hidden
    $deadline = [DateTime]::UtcNow.AddSeconds(30)
    $screenshotReady = $false
    while ([DateTime]::UtcNow -lt $deadline) {
        if ((Test-Path -LiteralPath $ScreenshotPath) -and (Get-Item -LiteralPath $ScreenshotPath).Length -ge 1024) {
            $screenshotReady = $true
            break
        }
        if ($process.HasExited) {
            break
        }
        Start-Sleep -Milliseconds 250
    }

    if (-not $process.HasExited) {
        try { $process.Kill($true) } catch { try { $process.Kill() } catch { } }
    }
    if (-not $screenshotReady) {
        if ($process.HasExited -and $process.ExitCode -ne 0) {
            throw "Edge render failed with exit code $($process.ExitCode) for ${Width}x${Height}"
        }
        throw "Edge render timed out without a screenshot for ${Width}x${Height}"
    }
}

# The v2 template uses quoted attributes and flat, explicitly closed chapters.
function Get-HtmlAttribute([string]$Tag, [string]$Name) {
    $pattern = '(?is)\s' + $Name + '\s*=\s*(["''])(.*?)\1'
    return [Net.WebUtility]::HtmlDecode([regex]::Match($Tag, $pattern).Groups[2].Value)
}

function Get-Label([string]$Markup) {
    $text = [Net.WebUtility]::HtmlDecode(($Markup -replace '<[^>]*>', ''))
    return ($text -replace '\s+', ' ').Trim()
}

function Get-Elements([string]$Markup, [string]$Tag) {
    [regex]::Matches($Markup, "(?is)(<$Tag\b[^>]*>)(.*?)</$Tag\s*>")
}

function Get-LocalLinks([string]$Markup) {
    Get-Elements $Markup 'a' | Where-Object {
        (Get-HtmlAttribute $_.Groups[1].Value 'href').StartsWith('#')
    }
}

function Get-HtmlIds([string]$Markup) {
    foreach ($tag in [regex]::Matches($Markup, '(?is)<[a-z][^>]*\sid\s*=[^>]*>')) {
        Get-HtmlAttribute $tag.Value 'id'
    }
}

function Get-HeadingText([string]$Markup) {
    # Keep numbers that belong to a title, e.g. "7日统计".
    $text = $Markup -replace '(?i)<span\b[^>]*>\s*(\d+(?:\.\d+)*)\s*</span>', '$1 '
    return (Get-Label $text) -replace '^\d+(?:\.\d+)*(?:[.、)）\s]+|$)', ''
}

function Test-DocumentLayout($Checks, [string]$Markup, [string]$Kind) {
    $detail = $Kind -eq 'detail'
    $expected = if ($detail) { 'requirement,solution,scope' } else { 'background,goal,solution' }
    $hero = Get-Elements $Markup 'header' | Where-Object {
        (Get-HtmlAttribute $_.Groups[1].Value 'class') -match '(^|\s)hero(\s|$)'
    } | Select-Object -First 1
    $intro = foreach ($p in (Get-Elements $hero.Value 'p')) {
        $key = Get-HtmlAttribute $p.Groups[1].Value 'data-intro'
        if ($key) {
            $paragraph = Get-Label $p.Groups[2].Value
            if ($paragraph -and $paragraph -notmatch '^(背景|目标|方案|需求|实现|范围)[：:]?$') { $key } else { '(empty)' }
        }
    }
    $order = $intro -join ','
    Add-CheckResult $Checks "$Kind-intro" ($order -ceq $expected) "expected nonempty hero paragraphs $expected; found [$order]"

    $nav = Get-Elements $Markup 'nav' | Where-Object {
        (Get-HtmlAttribute $_.Groups[1].Value 'class') -match '(^|\s)document-nav(\s|$)'
    } | Select-Object -First 1
    $links = @(Get-LocalLinks $nav.Value)
    $main = Get-Elements $Markup 'main' | Select-Object -First 1
    $sections = @(Get-Elements $main.Value 'section')
    $ids = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    $issues = @()
    foreach ($id in (Get-HtmlIds $Markup)) {
        if (-not $ids.Add($id)) { $issues += "duplicate id '$id'" }
    }
    $titles = @()
    $targets = @()
    foreach ($section in $sections) {
        $id = Get-HtmlAttribute $section.Groups[1].Value 'id'
        $body = $section.Groups[2].Value
        $headings = @(Get-Elements $body 'h2')
        $title = Get-HeadingText $headings[0].Value
        if ($headings.Count -ne 1 -or !$title -or $id -notmatch '^\S+$') {
            $issues += "chapter '$id' needs an id and one h2"
        }
        $titles += $title
        $targets += @{ href = "#$id"; label = $title }
        if ($detail) {
            foreach ($sub in (Get-Elements $body 'h3')) {
                $subId = Get-HtmlAttribute $sub.Groups[1].Value 'id'
                $label = Get-HeadingText $sub.Groups[2].Value
                if ($sub.Index -lt $headings[0].Index -or !$label -or $subId -notmatch '^\S+$') {
                    $issues += "chapter '$id' requires named h3 elements with ids after h2"
                }
                $targets += @{ href = "#$subId"; label = $label }
            }
        }
    }
    if ($detail -and ($targets.Count -ne [regex]::Matches($main.Value, '(?i)<h[23]\b').Count -or
            $sections.Count -ne [regex]::Matches($main.Value, '(?i)<section\b').Count)) {
        $issues += 'use flat sections with all h2 and h3 headings inside chapters'
    }
    if ($links.Count -ne $targets.Count -or !$links.Count) {
        $issues += "found $($links.Count) links for $($targets.Count) headings"
    }
    for ($i = 0; $i -lt [Math]::Min($links.Count, $targets.Count); $i++) {
        $href = Get-HtmlAttribute $links[$i].Groups[1].Value 'href'
        $label = Get-HeadingText $links[$i].Groups[2].Value
        $target = $targets[$i]
        if ($href -cne $target.href -or $label -cne $target.label) {
            $issues += "link '$href $label' should match '$($target.href) $($target.label)'"
        }
    }
    $message = if ($issues.Count) { $issues -join '; ' } else { "$($targets.Count) matching links and headings" }
    Add-CheckResult $Checks "$Kind-navigation" (!$issues.Count) $message

    if ($detail) {
        Test-DetailChapters $Checks $Markup $ids $sections $titles
        return
    }

    $prefix = @('需求背景与目标', '总体解决方案', '整体架构', '核心业务流程')
    if ($titles[2] -eq '功能关系与改造范围') { $prefix[2] = $titles[2] }
    $suffix = @('影响范围与风险', '实施计划与验收')
    $required = $prefix + $suffix
    $reserved = $required + @('功能关系与改造范围', '整体架构')
    $sequence = @($titles | Where-Object { $_ -in $reserved -or $_ -like '附录*' })
    $last = $titles.Count - 1
    if ($titles[$last] -like '附录*') {
        $required += $titles[$last]
        $last--
    }
    $valid = $last -ge 5 -and ($titles[0..3] -join '|') -eq ($prefix -join '|') -and
        ($titles[($last - 1)..$last] -join '|') -eq ($suffix -join '|') -and
        ($sequence -join '|') -eq ($required -join '|')
    Add-CheckResult $Checks 'concept-sequence' $valid "expected $($required -join ' / '); found $($titles -join ' / ')"
}

function Test-DetailChapters($Checks, $Markup, $Ids, $Sections, $Titles) {
    $full = @('需求与实现概述', '现状与改造范围', '技术架构与模块设计', '核心流程设计', '功能详细设计')
    $short = @('需求与实现概述', '改造范围与处理流程', '功能详细设计')
    $prefix = if ($Titles[1] -eq $short[1]) { $short } else { $full }
    $suffix = @('影响范围与上线方案', '开发任务与计划', '测试与验收', '待工程师确认事项', '附录')
    $reserved = $full + $short + $suffix
    $sequence = @($Titles | Where-Object { $_ -in $reserved -or $_ -like '附录*' })
    $last = $Titles.Count - 1
    $valid = $Titles.Count -ge ($prefix.Count + $suffix.Count) -and $Titles[$last] -like '附录*' -and
        ($Titles[0..($prefix.Count - 1)] -join '|') -eq ($prefix -join '|') -and
        ($Titles[($last - 4)..($last - 1)] -join '|') -eq ($suffix[0..3] -join '|') -and
        $sequence.Count -eq ($prefix.Count + $suffix.Count)
    Add-CheckResult $Checks 'detail-sequence' $valid "expected $($prefix -join ' / ') / ... / $($suffix -join ' / '); found $($Titles -join ' / ')"

    $broken = foreach ($link in (Get-LocalLinks $Markup)) {
        $href = Get-HtmlAttribute $link.Groups[1].Value 'href'
        if ($href.Length -eq 1 -or !$Ids.Contains($href.Substring(1))) { $href }
    }
    Add-CheckResult $Checks 'detail-anchors' (!$broken) "unresolved internal links: $($broken -join ', ')"

    # Each feature owns the text following its h3 up to the next h3.
    $issues = @()
    if ($valid) {
        $destinations = @{}
        foreach ($i in 0, 1) {
            $chapter = $Sections[$last - 3 + $i]
            $name = @('tasks', 'tests')[$i]
            if ((Get-HtmlAttribute $chapter.Groups[1].Value 'id') -cne $name) {
                $issues += "expected chapter id '$name'"
            }
            $destinations[$name] = @(Get-HtmlIds $chapter.Value)
        }
        $body = $Sections[$prefix.Count - 1].Groups[2].Value
        $features = [regex]::Matches($body, '(?is)<h3\b[^>]*>(.*?)</h3\s*>(.*?)(?=<h3\b|\z)')
        if (!$features.Count) { $issues += 'feature chapter needs h3' }
        foreach ($feature in $features) {
            $refs = @(foreach ($link in (Get-LocalLinks $feature.Groups[2].Value)) {
                (Get-HtmlAttribute $link.Groups[1].Value 'href').Substring(1)
            })
            foreach ($name in 'tasks', 'tests') {
                if (!($refs | Where-Object { $_ -cin $destinations[$name] })) {
                    $issues += "'$(Get-Label $feature.Groups[1].Value)' missing link to $name or an entry"
                }
            }
        }
    } else { $issues += 'fix chapter sequence first' }
    $message = if ($issues.Count) { $issues -join '; ' } else { "$($features.Count) features linked to tasks and tests" }
    Add-CheckResult $Checks 'detail-trace' (!$issues.Count) $message
}

$resolvedPath = (Resolve-Path -LiteralPath $HtmlPath).Path
if ([IO.Path]::GetExtension($resolvedPath) -ne '.html') {
    throw "Input must be an .html file: $resolvedPath"
}

$content = Get-Content -LiteralPath $resolvedPath -Raw -Encoding UTF8
$checks = [System.Collections.Generic.List[object]]::new()

Add-CheckResult $checks 'doctype' ($content -match '(?is)^\s*<!doctype\s+html>') 'HTML5 doctype'
Add-CheckResult $checks 'lang-zh-cn' ($content -match '(?is)<html[^>]+lang=["'']zh-CN["'']') 'html lang=zh-CN'
Add-CheckResult $checks 'charset-utf8' ($content -match '(?is)<meta[^>]+charset=["'']?UTF-8') 'UTF-8 charset'
Add-CheckResult $checks 'viewport' ($content -match '(?is)<meta[^>]+name=["'']viewport["'']') 'responsive viewport'
Add-CheckResult $checks 'title' ($content -match '(?is)<title>\s*[^<]+</title>') 'non-empty title'
if (-not $AllowTemplatePlaceholders) {
    $placeholderMatches = [regex]::Matches($content, '\{\{[A-Z0-9_]+\}\}')
    Add-CheckResult $checks 'no-template-placeholders' ($placeholderMatches.Count -eq 0) "unresolved placeholders found: $($placeholderMatches.Count)"
}
Add-CheckResult $checks 'single-file-style' ($content -match '(?is)<style(?:\s[^>]*)?>.*?</style>') 'inline CSS'
Add-CheckResult $checks 'dark-design-token' (($content -match '(?i)--paper\s*:\s*#0d1417') -or ($content -match '(?i)background(?:-color)?\s*:\s*#0d1417')) 'TAIMM dark background token'
Add-CheckResult $checks 'semantic-colors' (($content -match '(?i)#5fd6c7') -and ($content -match '(?i)#edc56d') -and ($content -match '(?i)#ff826d')) 'primary, core and risk semantic colors'
Add-CheckResult $checks 'serif-headings' ($content -match '(?is)h1[^}]*font-family\s*:[^;}]*Georgia') 'serif heading typography'
Add-CheckResult $checks 'body-typography' ($content -match '(?is)body[^}]*font-family\s*:[^;}]*(Bahnschrift|Microsoft YaHei)') 'TAIMM body typography'
Add-CheckResult $checks 'hero' ($content -match '(?is)class=["''][^"'']*\bhero\b') 'hero section'
Add-CheckResult $checks 'navigation' ($content -match '(?is)<nav\b') 'section navigation'
Add-CheckResult $checks 'main' ($content -match '(?is)<main\b') 'semantic main'
Add-CheckResult $checks 'footer' ($content -match '(?is)<footer\b') 'document footer'
Add-CheckResult $checks 'mobile-media' ($content -match '(?is)@media\s*\([^)]*max-width') 'mobile media query'
Add-CheckResult $checks 'print-media' ($content -match '(?is)@media\s+print') 'print stylesheet'
Add-CheckResult $checks 'reduced-motion' ($content -match '(?is)prefers-reduced-motion') 'reduced motion support'
Add-CheckResult $checks 'wide-component-scroll' ($content -match '(?is)overflow-x\s*:\s*auto') 'component-level horizontal scrolling'

$remotePatterns = @(
    '(?is)<script[^>]+src\s*=\s*["'']https?://',
    '(?is)<link[^>]+href\s*=\s*["'']https?://',
    '(?is)<img[^>]+src\s*=\s*["'']https?://',
    '(?is)@import\s+(?:url\()?\s*["'']?https?://',
    '(?is)url\(\s*["'']?https?://'
)
$remoteMatches = @($remotePatterns | Where-Object { $content -match $_ })
Add-CheckResult $checks 'offline-no-remote-assets' ($remoteMatches.Count -eq 0) "remote dependency patterns found: $($remoteMatches.Count)"
Add-CheckResult $checks 'html-closed' ($content.TrimEnd().EndsWith('</html>', [StringComparison]::OrdinalIgnoreCase)) 'closing html tag'

$markup = $content -replace '(?is)<!--.*?-->|<(style|script)\b[^>]*>.*?</\1\s*>', ''
$rootTag = [regex]::Match($markup, '(?is)<html\b[^>]*>').Value
$isConcept = (Get-HtmlAttribute $rootTag 'data-document-kind') -eq 'conceptual-design'
$hasLayout = $rootTag -match '\sdata-concept-layout(?=[\s=>])'
if ($hasLayout -and -not $isConcept) {
    Add-CheckResult $checks 'concept-layout-version' $false 'concept layout requires data-document-kind="conceptual-design"'
}
if ($isConcept) {
    if ($hasLayout) {
        $layout = Get-HtmlAttribute $rootTag 'data-concept-layout'
        Add-CheckResult $checks 'concept-layout-version' ($layout -ceq 'v2') "expected v2; found '$layout'"
        if ($layout -ceq 'v2') { Test-DocumentLayout $checks $markup 'concept' }
    }
    $requiredConceptDimensions = @('change', 'context', 'as-is', 'to-be', 'logic', 'impact', 'acceptance', 'evidence')
    $coveredConceptDimensions = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($match in [regex]::Matches($markup, '(?is)\bdata-concept-dimension=["'']([^"'']+)["'']')) {
        foreach ($dimension in $match.Groups[1].Value -split '\s+') {
            if (-not [string]::IsNullOrWhiteSpace($dimension)) {
                [void]$coveredConceptDimensions.Add($dimension)
            }
        }
    }
    $missingConceptDimensions = @($requiredConceptDimensions | Where-Object { -not $coveredConceptDimensions.Contains($_) })
    Add-CheckResult $checks 'conceptual-design-coverage' ($missingConceptDimensions.Count -eq 0) "missing conceptual dimensions: $($missingConceptDimensions -join ', ')"
}

if ($rootTag -match '\sdata-detail-layout(?=[\s=>])') {
    $layout = Get-HtmlAttribute $rootTag 'data-detail-layout'
    $validLayout = (Get-HtmlAttribute $rootTag 'data-document-kind') -eq 'detailed-design' -and $layout -ceq 'v2'
    Add-CheckResult $checks 'detail-layout-version' $validLayout 'expected detailed-design with layout v2'
    if ($validLayout) { Test-DocumentLayout $checks $markup 'detail' }
}

$renderInfo = $null
if (-not $SkipRender) {
    $edgePath = Find-Edge
    if (-not $edgePath) {
        Add-CheckResult $checks 'edge-available' $false 'Microsoft Edge executable not found'
    } else {
        Add-CheckResult $checks 'edge-available' $true $edgePath
        if ([string]::IsNullOrWhiteSpace($OutputDirectory)) {
            $OutputDirectory = Join-Path ([IO.Path]::GetTempPath()) ("taimm-html-doc-qa-" + [Guid]::NewGuid().ToString('N'))
        }
        $outputFullPath = [IO.Path]::GetFullPath($OutputDirectory)
        New-Item -ItemType Directory -Path $outputFullPath -Force | Out-Null
        $baseName = [IO.Path]::GetFileNameWithoutExtension($resolvedPath)
        $desktopPath = Join-Path $outputFullPath ($baseName + '-1440.png')
        $mobilePath = Join-Path $outputFullPath ($baseName + '-390.png')
        $uri = ([Uri]$resolvedPath).AbsoluteUri
        try {
            $renderResult = $null
            $playwrightRuntime = Find-PlaywrightRuntime
            if ($playwrightRuntime) {
                $renderResult = Invoke-PlaywrightRender -Runtime $playwrightRuntime -HtmlFile $resolvedPath -OutputPath $outputFullPath -EdgePath $edgePath
                $desktopPath = $renderResult.desktopPath
                $mobilePath = $renderResult.mobilePath
            } else {
                $profileDirectory = Join-Path $outputFullPath 'edge-profile'
                New-Item -ItemType Directory -Path $profileDirectory -Force | Out-Null
                Invoke-EdgeScreenshot -EdgePath $edgePath -Uri $uri -ScreenshotPath $desktopPath -Width 1440 -Height 1000 -ProfileDirectory $profileDirectory
                Invoke-EdgeScreenshot -EdgePath $edgePath -Uri $uri -ScreenshotPath $mobilePath -Width 390 -Height 844 -ProfileDirectory $profileDirectory
            }
            Add-CheckResult $checks 'desktop-render' $true $desktopPath
            Add-CheckResult $checks 'mobile-render' $true $mobilePath
            $renderInfo = [pscustomobject]@{
                outputDirectory = $outputFullPath
                desktopScreenshot = $desktopPath
                mobileScreenshot = $mobilePath
                desktopFull = $renderResult.desktopFull
                mobileFull = $renderResult.mobileFull
                desktopParts = @($renderResult.desktopParts | Where-Object { $_ })
                mobileParts = @($renderResult.mobileParts | Where-Object { $_ })
                cleanupRequired = $true
            }
        } catch {
            Add-CheckResult $checks 'browser-render' $false $_.Exception.Message
        }
    }
}

$failed = @($checks | Where-Object { -not $_.passed })
$result = [pscustomobject]@{
    htmlPath = $resolvedPath
    passed = ($failed.Count -eq 0)
    failedCount = $failed.Count
    checks = $checks
    render = $renderInfo
}

if ($Json) {
    $result | ConvertTo-Json -Depth 6
} else {
    foreach ($check in $checks) {
        $mark = if ($check.passed) { '[PASS]' } else { '[FAIL]' }
        Write-Output "$mark $($check.name): $($check.evidence)"
    }
    if ($renderInfo) {
        Write-Output "Desktop screenshot: $($renderInfo.desktopScreenshot)"
        Write-Output "Mobile screenshot: $($renderInfo.mobileScreenshot)"
        if ($renderInfo.desktopFull) { Write-Output "Desktop full page: $($renderInfo.desktopFull)" }
        if ($renderInfo.mobileFull) { Write-Output "Mobile full page: $($renderInfo.mobileFull)" }
        foreach ($part in $renderInfo.desktopParts) { Write-Output "Desktop segment: $part" }
        foreach ($part in $renderInfo.mobileParts) { Write-Output "Mobile segment: $part" }
        Write-Output "Inspect all screenshots visually, then safely remove: $($renderInfo.outputDirectory)"
    }
    Write-Output "Overall passed: $($result.passed)"
}

if (-not $result.passed) {
    exit 1
}
