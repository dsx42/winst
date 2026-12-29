#Requires -Version 5.1

function ConvertFrom-WinstProductVersionText {
    <#
    .SYNOPSIS
        从发布模块或旧开发树中读取 Get-WinstProductVersion 的字面量返回值。

    .PARAMETER Text
        含 Get-WinstProductVersion 定义的源码文本。

    .OUTPUTS
        [string] 版本号，没有内嵌版本时为空串
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Text)

    if (-not $Text) { return '' }

    $parseErrors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseInput(
        $Text, 'winst', [ref]$null, [ref]$parseErrors)

    if ($parseErrors) { throw ('无法解析版本脚本：{0}' -f $parseErrors[0].Message) }

    $definitions = $ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
            $node.Name -eq 'Get-WinstProductVersion'
        }, $true)

    if (-not $definitions.Count) { throw '版本脚本缺少 Get-WinstProductVersion 函数。' }

    foreach ($definition in $definitions) {
        $returns = $definition.Body.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.ReturnStatementAst]
            }, $true)

        foreach ($statement in $returns) {
            $pipeline = $statement.Pipeline
            if (-not $pipeline) { continue }
            foreach ($element in @($pipeline.PipelineElements)) {
                $expression = $element.Expression
                if ($expression -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
                    $value = ([string]$expression.Value).Trim()
                    if ($value) { return $value }
                }
            }
        }
    }

    return ''
}
