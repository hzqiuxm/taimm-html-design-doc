# Run from either Windows PowerShell 5.1 or pwsh. No browser or test modules required.
$ErrorActionPreference = 'Stop'
$validator = Join-Path $PSScriptRoot '../scripts/Test-HtmlDesignDoc.ps1'
$template = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../assets/design-doc-template.html') -Encoding UTF8 -Raw
$style = [regex]::Match($template, '(?is)<style\b.*?</style>').Value
$tempHtml = Join-Path ([IO.Path]::GetTempPath()) ("detail-" + [Guid]::NewGuid().ToString('N') + '.html')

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

$layout = ' data-detail-layout="v2"'
$headings = @('需求与实现概述','现状与改造范围','技术架构与模块设计','核心流程设计','功能详细设计','接口设计','影响范围与上线方案','开发任务与计划','测试与验收','待工程师确认事项','附录 A')
$ids = @('overview','scope','modules','flow','features','api','impact','tasks','tests','pending','sources')
$subLink = '<a href="#filter"><span>5.1</span> 日期筛选</a>'
$subHeading = '<h3 id="filter">日期筛选</h3>'
$links = for ($i = 0; $i -lt $headings.Count; $i++) {
    $link = "<a href='#$($ids[$i])'>$($headings[$i])</a>"
    if ($i -eq 4) { $link += $subLink }
    $link
}
$chapters = for ($i = 0; $i -lt $headings.Count; $i++) {
    $body = switch ($ids[$i]) {
        'features' { "$subHeading<p>见 <a href='#D01'>D01</a>、<a href='#T01'>T01</a></p>" }
        'tasks' { '<p id="D01">开发筛选条件</p>' }
        'tests' { '<p id="T01">验证边界输入</p>' }
        default { '<p>正文</p>' }
    }
    "<section id='$($ids[$i])'><h2><span>$($i+1)</span> $($headings[$i])</h2>$body</section>"
}
$html = @"
<!DOCTYPE html><html lang="zh-CN" data-document-kind="detailed-design"$layout>
<head><meta charset="UTF-8"><meta name="viewport" content="width=device-width"><title>详设</title>$style</head>
<body><header class="page hero" id="top">
<p data-intro="requirement">筛选工单</p><p data-intro="solution"><b>实现</b>查询过滤</p><p data-intro="scope">后台</p>
</header><nav class="document-nav">$links</nav>
<main>$chapters</main><footer><a href="#top">返回顶部</a><a href="other.html#links">资料</a></footer></body></html>
"@
$compact = $html.Replace('现状与改造范围', '改造范围与处理流程')
foreach ($i in 2, 3, 5) {
    $compact = $compact.Replace($links[$i], '').Replace($chapters[$i], '')
}
$other = '<h3 id="sort">排序</h3>'
$two = $html.Replace($subLink, '<a href="#sort">排序</a>' + $subLink).Replace($subHeading, $other + $subHeading)
try {
    $fragment = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../assets/detail-layout.html') -Encoding UTF8 -Raw
    $css = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../assets/detail-layout.css') -Encoding UTF8 -Raw
    $example = $template.Replace('</style>', "$css</style>").Replace('data-document-kind="{{DOCUMENT_KIND}}"', 'data-document-kind="detailed-design"' + $layout)
    $example = $example -replace '(?is)<header\b.*?</main>', $fragment
    $filled = $example -replace '\{\{[A-Z0-9_]+\}\}', '测试内容'
    Assert-Layout 'shipped template with content' $filled
    Assert-Layout 'shipped template with empty scope' ($example.Replace('{{SCOPE}}','') -replace '\{\{[A-Z0-9_]+\}\}', '测试内容') 'detail-intro'
    Assert-Layout 'regular detail with feature and task links' $html
    Assert-Layout 'compact detail with no optional chapter' $compact
    Assert-Layout 'links to whole chapters' $html.Replace('#T01','#tests').Replace('#D01','#tasks')
    Assert-Layout 'legacy detail' $html.Replace($layout,'').Replace('需求与实现概述','基线').Replace('data-intro','data-other')
    Assert-Layout 'ordinary report' $html.Replace($layout,'').Replace('detailed-design','report').Replace('data-intro','data-other')
    Assert-Layout 'unknown version' $html.Replace('"v2"','"v3"') 'detail-layout-version'
    Assert-Layout 'kind mismatch' $html.Replace('detailed-design','report') 'detail-layout-version'
    Assert-Layout 'empty intro label' $html.Replace('查询过滤','<!--未填写-->&nbsp;') 'detail-intro'
    Assert-Layout 'missing intro' $html.Replace('data-intro="requirement"','') 'detail-intro'
    Assert-Layout 'misplaced intro' $html.Replace('requirement','tmp').Replace('solution','requirement').Replace('tmp','solution') 'detail-intro'
    Assert-Layout 'missing h2 link' $html.Replace($links[1],'') 'detail-navigation'
    Assert-Layout 'missing h3 link' $html.Replace($subLink,'') 'detail-navigation'
    Assert-Layout 'missing h3 id' $html.Replace('id="filter"','') 'detail-navigation'
    Assert-Layout 'missing h2' $html.Replace('<h2><span>1</span> 需求与实现概述</h2>','') 'detail-navigation'
    Assert-Layout 'incorrect h3 label' $html.Replace($subHeading,'<h3 id="filter">不同的标题</h3>') 'detail-navigation'
    Assert-Layout 'rich text in heading' $html.Replace($subHeading,'<h3 id="filter"><span>5.1</span><span>日期</span>筛选</h3>')
    Assert-Layout 'numbers in title' $html.Replace('日期筛选','7日统计').Replace('>7日统计</h3>', '>30日统计</h3>') 'detail-navigation'
    Assert-Layout 'wrong order in navigation' $html.Replace($links[0],'tmp').Replace($links[1],$links[0]).Replace('tmp',$links[1]) 'detail-navigation'
    Assert-Layout 'duplicate id' $html.Replace('<footer>', '<footer id="T01">') 'detail-navigation'
    Assert-Layout 'misplaced subheading' $html.Replace('<main>','<main><h3>其他</h3>') 'detail-navigation'
    Assert-Layout 'duplicate required chapter' $html.Replace('接口设计','核心流程设计') 'detail-sequence'
    Assert-Layout 'wrong first chapter' $html.Replace('需求与实现概述','源码清单') 'detail-sequence'
    Assert-Layout 'missing appendix' $html.Replace($links[10],'').Replace($chapters[10],'') 'detail-sequence'
    Assert-Layout 'no feature subheading' $html.Replace($subLink,'').Replace($subHeading,'') 'detail-trace'
    Assert-Layout 'only second feature has both links' $two 'detail-trace'
    Assert-Layout 'each feature has both links' $two.Replace($other, $other + '<a href="#D01">开发</a><a href="#T01">验收</a>')
    Assert-Layout 'first feature has only task link' $two.Replace($other, $other + '<a href="#tasks">计划</a>') 'detail-trace'
    Assert-Layout 'no task reference' $html.Replace('#D01','#filter') 'detail-trace'
    Assert-Layout 'no test reference' $html.Replace('#T01','#tasks') 'detail-trace'
    Assert-Layout 'broken body link' $html.Replace('#T01','#T02') 'detail-anchors'
    Assert-Layout 'broken footer link' $html.Replace('#top','#other') 'detail-anchors'
    Assert-Layout 'commented anchor' $html.Replace('<p id="T01">','<!--<p id="T01">--><p>') 'detail-anchors'
    Assert-Layout 'empty main' ($html -replace '(?s)<main>.*?</main>', '<main></main>') 'detail-sequence'
} finally {
    Remove-Item -LiteralPath $tempHtml -ErrorAction SilentlyContinue
}
exit 0
