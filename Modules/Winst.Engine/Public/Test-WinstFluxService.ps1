#Requires -Version 5.1

function Test-WinstFluxService {
    # 准备阶段只查询管理服务，不创建任务。提交时仍按实测结果选择引擎。
    param([hashtable]$Config)

    try {
        $null = Get-WinstFluxService -Config $Config
        return $true
    } catch [Management.Automation.PipelineStoppedException] { throw }
    catch {
        Write-Verbose ('FluxDown 管理服务不可用：' + $_.Exception.Message)
        return $false
    }
}
