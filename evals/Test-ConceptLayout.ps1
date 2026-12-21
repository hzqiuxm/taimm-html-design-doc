# Run from either Windows PowerShell 5.1 or pwsh. No browser or test modules required.
$ErrorActionPreference = 'Stop'
$validator = Join-Path $PSScriptRoot '../scripts/Test-HtmlDesignDoc.ps1'
$template = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../assets/design-doc-template.html') -Encoding UTF8 -Raw
$style = [regex]::Match($template, '(?is)<style\b.*?</style>').Value
$tempHtml = Join-Path ([IO.Path]::GetTempPath()) ("concept-" + [Guid]::NewGuid().ToString('N') + '.html')

function Assert-Layout {
    param([string]$Name, [string]$Html, [string]$Failure)
    [IO.File]::WriteAllText($tempHtml, $Html, [Text.Encoding]::UTF8)
    $result = (& $validator -HtmlPath $tempHtml -SkipRender -Json) | ConvertFrom-Json
    $failed = @($result.checks | Where-Object { -not $_.passed })
    if (($result.passed -ne (-not $Failure)) -or ($Failure -and $Failure -notin $failed.name)) {
        throw "Unexpected result for ${Name}: $($failed | ConvertTo-Json -Compress)"
    }
    Write-Output "[PASS] $Name"
}

$layout = ' data-concept-layout="v2"'
$headings = @('需求背景与目标','总体解决方案','整体架构','核心业务流程','订单规则','影响范围与风险','实施计划与验收','附录')
$links = for ($i = 0; $i -lt $headings.Count; $i++) {
    "<a href='#s$i'><span>0$($i+1)</span> $($headings[$i])</a>"
}
$sections = for ($i = 0; $i -lt $headings.Count; $i++) {
    "<section id='s$i'><h2>$($headings[$i])</h2><p>正文</p></section>"
}
$html = @"
<!DOCTYPE html><html lang="zh-CN" data-document-kind="conceptual-design"$layout>
<head><meta charset="UTF-8"><meta name="viewport" content="width=device-width"><title>概设</title>$style</head>
<body><header class="page hero">
<p data-intro="background">手动确认</p><p data-intro="goal">减少漏单</p><p data-intro="solution">主动提醒</p>
</header><nav class="document-nav">$links</nav>
<main data-concept-dimension="change context as-is to-be logic impact acceptance evidence">$sections</main>
<footer>测试</footer></body></html>
"@
$legacy = $html.Replace($layout, '').Replace('整体架构','新增功能').Replace('data-intro','data-other')
try {
    $fragment = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../assets/concept-layout.html') -Encoding UTF8 -Raw
    $example = ($template -replace '(?is)<header\b.*?</main>', $fragment).Replace('data-document-kind="{{DOCUMENT_KIND}}"', 'data-document-kind="conceptual-design"' + $layout)
    $filled = $example -replace '\{\{[A-Z0-9_]+\}\}', '测试内容'
    Assert-Layout 'shipped template with content' $filled
    Assert-Layout 'intro label with no goal' ($example.Replace('{{GOAL}}','') -replace '\{\{[A-Z0-9_]+\}\}', '测试内容') 'concept-intro'
    Assert-Layout 'legacy design' $legacy
    Assert-Layout 'missing legacy coverage' $legacy.Replace('change context','context') 'conceptual-design-coverage'
    Assert-Layout 'report' $legacy.Replace('conceptual-design','report').Replace('change context','context')
    Assert-Layout 'standard with optional sections' $html
    Assert-Layout 'small change and no appendix' $html.Replace('整体架构','功能关系与改造范围').Replace($links[7],'').Replace($sections[7],'')
    Assert-Layout 'six required chapters only' $html.Replace($links[4],'').Replace($sections[4],'').Replace($links[7],'').Replace($sections[7],'')
    Assert-Layout 'empty main' ($html -replace '(?s)<section.*</section>', '') 'concept-navigation'
    Assert-Layout 'no chapter title' $html.Replace('<h2>订单规则</h2>', '') 'concept-navigation'
    Assert-Layout 'crossed links' $html.Replace('#s1','#s0') 'concept-navigation'
    Assert-Layout 'misplaced appendix' $html.Replace('订单规则','附录 A') 'concept-sequence'
    Assert-Layout 'swapped chapters' $html.Replace('整体架构','TEMP').Replace('核心业务流程','整体架构').Replace('TEMP','核心业务流程') 'concept-sequence'
    Assert-Layout 'missing document kind on v2' $html.Replace('data-document-kind="conceptual-design"','') 'concept-layout-version'
    Assert-Layout 'unknown version' $html.Replace('"v2"', '"v3"') 'concept-layout-version'
    Assert-Layout 'unfilled intro' $html.Replace('减少漏单', '<!--未填写-->&nbsp;') 'concept-intro'
    Assert-Layout 'misordered intro' $html.Replace('data-intro="goal"','data-intro="last"').Replace('data-intro="solution"','data-intro="goal"').Replace('data-intro="last"','data-intro="solution"') 'concept-intro'
    Assert-Layout 'wrong nav title' $html.Replace('<h2>订单规则', '<h2>优先级') 'concept-navigation'
    Assert-Layout 'empty anchor' $html.Replace('#s1', '#') 'concept-navigation'
    Assert-Layout 'duplicate target' $html.Replace('<footer>', "<footer id='s1'>") 'concept-navigation'
    Assert-Layout 'missing link' $html.Replace($links[0], '') 'concept-navigation'
    Assert-Layout 'wrong order' $html.Replace('整体架构','业务规则') 'concept-sequence'
    Assert-Layout 'missing risk chapter' $html.Replace($links[5],'').Replace($sections[5],'') 'concept-sequence'
} finally {
    Remove-Item -LiteralPath $tempHtml -ErrorAction SilentlyContinue
}

# Clear the exit status left by intentionally invalid fixtures.
exit 0
